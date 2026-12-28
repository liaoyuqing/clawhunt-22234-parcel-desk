import 'package:flutter_test/flutter_test.dart';
import 'package:parcel_desk/parcel_desk.dart';

void main() {
  test('PendingOp json round trip keeps idempotency data', () {
    final PendingOp op = PendingOp(
      kind: 'intake',
      waybill: 'W-1',
      idempotencyKey: 'key-1',
      slot: 'A-01',
      baseVersion: 2,
    );
    final PendingOp back = PendingOp.fromJson(op.toJson());
    expect(back.kind, 'intake');
    expect(back.waybill, 'W-1');
    expect(back.idempotencyKey, 'key-1');
    expect(back.slot, 'A-01');
    expect(back.baseVersion, 2);
  });

  test('Parcel json round trip keeps pickup code and version', () {
    const Parcel p = Parcel(
      id: 'P-1',
      waybill: 'W-1',
      state: 'shelved',
      slot: 'A-01',
      pickupCode: '123456',
      version: 3,
      station: 'NH01',
    );
    final Parcel back = Parcel.fromJson(p.toJson());
    expect(back.waybill, 'W-1');
    expect(back.pickupCode, '123456');
    expect(back.version, 3);
    expect(back.isWritable, isTrue);
  });
}
