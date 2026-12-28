import 'package:flutter/material.dart';

import '../data/api_client.dart';
import '../data/local_store.dart';
import '../data/models.dart';
import '../data/parcel_controller.dart';

class ParcelDeskApp extends StatelessWidget {
  const ParcelDeskApp({
    super.key,
    required this.api,
    required this.store,
    this.now,
    this.delay,
  });

  final ParcelApi api;
  final LocalStore store;
  final DateTime Function()? now;
  final Future<void> Function(Duration)? delay;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '南禾驿站值守台',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2F6B4F)),
        useMaterial3: true,
      ),
      home: ParcelDeskPage(api: api, store: store, now: now, delay: delay),
    );
  }
}

class ParcelDeskPage extends StatefulWidget {
  const ParcelDeskPage({
    super.key,
    required this.api,
    required this.store,
    this.now,
    this.delay,
  });

  final ParcelApi api;
  final LocalStore store;
  final DateTime Function()? now;
  final Future<void> Function(Duration)? delay;

  @override
  State<ParcelDeskPage> createState() => _ParcelDeskPageState();
}

class _ParcelDeskPageState extends State<ParcelDeskPage> {
  late final ParcelController _controller;
  final TextEditingController _scanController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller = ParcelController(
      api: widget.api,
      store: widget.store,
      now: widget.now,
      delay: widget.delay,
    );
    _controller.start();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scanController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _submitIntake() async {
    await _controller.intake(_scanController.text, _controller.selectedSlot);
  }

  Future<void> _openDetail(Parcel parcel) async {
    final Parcel? detail = await _controller.fetchDetail(parcel.id);
    if (!mounted || detail == null) return;
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        key: const Key('detail-dialog'),
        title: const Text('运单详情'),
        content: Text(
          '运单 ' + detail.waybill + '\n' +
          '状态 ' + _stateLabel(detail.state) + '\n' +
          '格口 ' + (detail.slot ?? '未上架') + '\n' +
          '版本 v' + detail.version.toString(),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _openPickup(Parcel parcel) async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => _PickupDialog(
        parcel: parcel,
        onConfirm: (String code) {
          _controller.pickup(parcel, code);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (BuildContext context, Widget? child) {
        final String wanted = _controller.scanValue ?? '';
        if (_scanController.text != wanted) {
          _scanController.value = TextEditingValue(
            text: wanted,
            selection: TextSelection.collapsed(offset: wanted.length),
          );
        }
        return Scaffold(
          appBar: AppBar(
            title: const Text('南禾驿站 · 值守台'),
            actions: <Widget>[
              IconButton(
                key: const Key('refresh-button'),
                tooltip: '刷新',
                icon: const Icon(Icons.refresh),
                onPressed: () => _controller.applyQuery(),
              ),
            ],
          ),
          body: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                child: TextField(
                  key: const Key('search-field'),
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    labelText: '搜索运单号 / 取件码 / 格口',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onSubmitted: (String value) => _controller.applyQuery(query: value),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Row(
                  children: <Widget>[
                    _filterChip('shelved', '待取'),
                    _filterChip('arrived', '待上架'),
                    _filterChip('picked', '已取'),
                  ],
                ),
              ),
              Card(
                margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text('到件入库', style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: TextField(
                              key: const Key('scan-field'),
                              controller: _scanController,
                              textInputAction: TextInputAction.done,
                              decoration: const InputDecoration(
                                labelText: '扫描运单号',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              onChanged: _controller.onScanChanged,
                              onSubmitted: (_) => _submitIntake(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          DropdownButton<String>(
                            key: const Key('slot-field'),
                            value: _controller.selectedSlot,
                            hint: const Text('待上架（不指定格口）'),
                            items: <DropdownMenuItem<String>>[
                              const DropdownMenuItem<String>(
                                value: null,
                                child: Text('待上架（不指定格口）'),
                              ),
                              ...ParcelController.slotOptions.map(
                                (String s) => DropdownMenuItem<String>(
                                  value: s,
                                  child: Text(s),
                                ),
                              ),
                            ],
                            onChanged: _controller.selectSlot,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        key: const Key('intake-button'),
                        onPressed: _submitIntake,
                        icon: const Icon(Icons.qr_code_scanner),
                        label: const Text('确认入库'),
                      ),
                    ],
                  ),
                ),
              ),
              if (_controller.notice != null)
                Container(
                  key: const Key('operation-notice'),
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  padding: const EdgeInsets.all(10),
                  color: _noticeColor(_controller.noticeKind),
                  child: Text(_controller.notice!),
                ),
              if (_controller.error != null)
                Container(
                  key: const Key('error-banner'),
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  padding: const EdgeInsets.all(10),
                  color: Colors.red.shade50,
                  child: Text(_controller.error!),
                ),
              if (_controller.loading) const LinearProgressIndicator(),
              Expanded(
                child: _controller.items.isEmpty && !_controller.loading
                    ? const Center(
                        key: Key('empty-state'),
                        child: Text('暂无符合条件的包裹'),
                      )
                    : ListView.builder(
                        itemCount: _controller.items.length,
                        itemBuilder: (BuildContext context, int index) {
                          final Parcel p = _controller.items[index];
                          return ListTile(
                            key: Key('parcel-' + p.waybill),
                            title: Text(p.waybill),
                            subtitle: Text(
                              (p.slot ?? '未上架') + ' · ' + _stateLabel(p.state) +
                                  ' · v' + p.version.toString(),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                IconButton(
                                  key: Key('detail-' + p.waybill),
                                  tooltip: '详情',
                                  icon: const Icon(Icons.info_outline),
                                  onPressed: () => _openDetail(p),
                                ),
                                if (p.state == 'shelved')
                                  TextButton(
                                    key: Key('pickup-' + p.waybill),
                                    onPressed: () => _openPickup(p),
                                    child: const Text('取件'),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              if (_controller.nextCursor != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: OutlinedButton(
                    key: const Key('load-more'),
                    onPressed: _controller.loadingMore ? null : _controller.loadMore,
                    child: Text(_controller.loadingMore ? '加载中…' : '加载更多'),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _filterChip(String value, String label) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        key: Key('state-' + value),
        label: Text(label),
        selected: _controller.stateFilter == value,
        onSelected: (_) => _controller.applyQuery(state: value),
      ),
    );
  }

  static String _stateLabel(String state) {
    switch (state) {
      case 'arrived':
        return '待上架';
      case 'shelved':
        return '待取';
      case 'picked':
        return '已取';
      case 'returned':
        return '已退回';
      case 'transferred':
        return '已转件';
      default:
        return state;
    }
  }

  static Color _noticeColor(String? kind) {
    if (kind == 'intake_success' || kind == 'pickup_success') return Colors.green.shade50;
    if (kind == 'intake_duplicate') return Colors.blue.shade50;
    if (kind == 'intake_version_conflict' || kind == 'intake_slot_occupied' || kind == 'pickup_retry') {
      return Colors.amber.shade50;
    }
    if (kind == 'intake_unknown' || kind == 'pickup_unknown') return Colors.orange.shade50;
    return Colors.red.shade50;
  }
}

class _PickupDialog extends StatefulWidget {
  const _PickupDialog({required this.parcel, required this.onConfirm});

  final Parcel parcel;
  final ValueChanged<String> onConfirm;

  @override
  State<_PickupDialog> createState() => _PickupDialogState();
}

class _PickupDialogState extends State<_PickupDialog> {
  final TextEditingController _codeController = TextEditingController();

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String code = _codeController.text.trim();
    final bool valid = code.isNotEmpty; // DEMO: no server-side code matching yet
    return AlertDialog(
      key: Key('pickup-dialog-' + widget.parcel.waybill),
      title: Text('核销取件 · ' + widget.parcel.waybill),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('格口 ' + (widget.parcel.slot ?? '未上架') + '，请输入面单上的 6 位取件码'),
          TextField(
            key: const Key('pickup-code'),
            controller: _codeController,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: '取件码'),
          ),
          if (code.isNotEmpty && !valid)
            const Text('取件码不符', key: Key('pickup-code-error')),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('pickup-confirm'),
          onPressed: valid
              ? () {
                  Navigator.of(context).pop();
                  widget.onConfirm(code);
                }
              : null,
          child: const Text('确认取件'),
        ),
      ],
    );
  }
}
