class Parcel {
  const Parcel({
    required this.id,
    required this.waybill,
    required this.state,
    required this.version,
    required this.station,
    this.slot,
    this.pickupCode,
  });

  final String id;
  final String waybill;
  final String state;
  final String? slot;
  final String? pickupCode;
  final int version;
  final String station;

  bool get isWritable => state == 'arrived' || state == 'shelved';

  factory Parcel.fromJson(Map<String, dynamic> json) {
    return Parcel(
      id: json['id'] as String,
      waybill: json['waybill'] as String,
      state: json['state'] as String,
      slot: json['slot'] as String?,
      pickupCode: json['pickup_code'] as String?,
      version: (json['version'] as num).toInt(),
      station: (json['station'] as String?) ?? 'NH01',
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'waybill': waybill,
      'state': state,
      'slot': slot,
      'pickup_code': pickupCode,
      'version': version,
      'station': station,
    };
  }
}

class ParcelPage {
  const ParcelPage({
    required this.items,
    this.nextCursor,
    this.etag,
    this.notModified = false,
  });

  final List<Parcel> items;
  final String? nextCursor;
  final String? etag;
  final bool notModified;
}

class AuthSession {
  const AuthSession({required this.accessToken, required this.expiresIn});

  final String accessToken;
  final int expiresIn;
}

class IntakeResult {
  const IntakeResult({required this.parcel, required this.created});

  final Parcel parcel;
  final bool created;
}

class PendingOp {
  PendingOp({
    required this.kind,
    required this.waybill,
    required this.idempotencyKey,
    this.parcelId,
    this.slot,
    this.pickupCode,
    this.baseVersion,
  });

  String kind;
  String waybill;
  String idempotencyKey;
  String? parcelId;
  String? slot;
  String? pickupCode;
  int? baseVersion;

  factory PendingOp.fromJson(Map<String, dynamic> json) {
    return PendingOp(
      kind: json['kind'] as String,
      waybill: json['waybill'] as String,
      idempotencyKey: json['idempotency_key'] as String,
      parcelId: json['parcel_id'] as String?,
      slot: json['slot'] as String?,
      pickupCode: json['pickup_code'] as String?,
      baseVersion: (json['base_version'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'kind': kind,
      'waybill': waybill,
      'idempotency_key': idempotencyKey,
      'parcel_id': parcelId,
      'slot': slot,
      'pickup_code': pickupCode,
      'base_version': baseVersion,
    };
  }
}
