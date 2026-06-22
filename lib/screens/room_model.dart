class Room {
  String name;
  int roomId;
  int addr;
  String mac;
  bool isMaster;
  bool meshOnly;
  int nodeType;
  bool protectedProxy;

  Room({
    required this.name,
    required this.roomId,
    required this.addr,
    required this.mac,
    this.isMaster = false,
    this.meshOnly = false,
    this.nodeType = 0x07,
    this.protectedProxy = false,
  });

  static const int typeSensor = 0x01;
  static const int typeFan = 0x02;
  static const int typeLight = 0x04;
  static const int typeDisplay = 0x08;
  static const int typeProxy = 0x10;

  bool get hasSensor => (nodeType & typeSensor) != 0;

  bool get hasFan => (nodeType & typeFan) != 0;

  bool get hasLight => (nodeType & typeLight) != 0;

  bool get hasDisplay => (nodeType & typeDisplay) != 0;

  // Master zählt immer als Proxy
  bool get isProxy => isMaster || (nodeType & typeProxy) != 0;

  Map<String, dynamic> toMap() =>
      {
        'name': name,
        'roomId': roomId,
        'addr': addr,
        'mac': mac,
        'isMaster': isMaster,
        'meshOnly': meshOnly,
        'nodeType': nodeType,
        'protectedProxy': protectedProxy,
      };

  factory Room.fromMap(Map<String, dynamic> map) {
    return Room(
      name:           map["name"]           as String? ?? "Unbekannt",
      roomId:         map["roomId"]         as int?    ?? 0,
      addr:           map["addr"]           as int?    ?? 0,
      mac:            map["mac"]            as String? ?? "",
      isMaster:       map["isMaster"]       as bool?   ?? false,
      meshOnly:       map["meshOnly"]       as bool?   ?? true,
      nodeType:       map["nodeType"]       as int?    ?? 0x07,
      protectedProxy: map["protectedProxy"] as bool?   ?? false,
    );
  }
}