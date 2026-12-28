import 'package:flutter/material.dart';

import 'data/api_client.dart';
import 'data/sqlite_local_store.dart';
import 'parcel_desk.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final SqliteLocalStore store = await SqliteLocalStore.open();
  const String base = String.fromEnvironment('API_BASE', defaultValue: 'http://10.0.2.2:8080');
  runApp(ParcelDeskApp(api: ParcelApi(baseUrl: base), store: store));
}
