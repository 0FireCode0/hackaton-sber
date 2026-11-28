import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dotwar_core/client.dart';
import 'package:dotwar_core/server.dart';

const _discoveryPort = 39842;

Future<String> findLanAddress() async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  );
  final addresses = interfaces
      .expand((i) => i.addresses)
      .map((i) => i.address)
      .toList();
  return addresses.firstWhere(
    (a) =>
        a.startsWith('192.168.') || a.startsWith('10.') || a.startsWith('172.'),
    orElse: () => addresses.isEmpty ? '127.0.0.1' : addresses.first,
  );
}

class LanHost {
  LanHost(this.name);
  final String name;
  final server = DotWarServer(lanOnly: true);
  RawDatagramSocket? _socket;
  Timer? _announce;
  String? address;
  int? get port => server.port;

  Future<DotWarClient> start() async {
    await server.listen(InternetAddress.anyIPv4, 0);
    address = await findLanAddress();
    try {
      final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      _socket = socket;
      void broadcast() {
        try {
          socket.send(
            utf8.encode(jsonEncode({'dotwar': 1, 'port': port, 'name': name})),
            InternetAddress('255.255.255.255'),
            _discoveryPort,
          );
        } on SocketException {
          /* Direct connection is available. */
        }
      }

      _announce = Timer.periodic(
        const Duration(seconds: 2),
        (_) => broadcast(),
      );
      broadcast();
    } on SocketException {
      /* Direct connection is available. */
    }
    final client = DotWarClient.local(server);
    final credentials = await client.call('/lan/session', {'name': name});
    client.token = credentials['token'] as String;
    return client;
  }

  Future<void> close() async {
    _announce?.cancel();
    _socket?.close();
    await server.close();
  }
}

class LanDiscovery {
  final servers = <String, (String name, DateTime time)>{};
  RawDatagramSocket? _socket;
  StreamSubscription<RawSocketEvent>? _subscription;

  Future<void> start(void Function() update) async {
    try {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        _discoveryPort,
        reuseAddress: true,
      );
      _socket = socket;
      _subscription = socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final packet = socket.receive();
        if (packet == null || packet.data.length > 1024) return;
        try {
          final msg = object(jsonDecode(utf8.decode(packet.data)));
          final port = msg['port'];
          final name = msg['name'];
          if (msg['dotwar'] == 1 &&
              port is int &&
              port > 0 &&
              port < 65536 &&
              name is String &&
              name.length <= 48) {
            servers['${packet.address.address}:$port'] = (name, DateTime.now());
            servers.removeWhere(
              (_, value) => DateTime.now().difference(value.$2).inSeconds > 10,
            );
            update();
          }
        } on FormatException {
          /* Ignore unrelated datagrams. */
        } on TypeError {
          /* Ignore unrelated datagrams. */
        }
      });
    } on SocketException {
      /* Direct connection is available. */
    }
  }

  void close() {
    unawaited(_subscription?.cancel());
    _socket?.close();
  }
}

Future<DotWarClient> connectLan(String address, String name) async {
  final uri = Uri.tryParse('http://${address.trim()}');
  final ip = uri == null ? null : InternetAddress.tryParse(uri.host);
  final bytes = ip?.rawAddress;
  final private =
      bytes != null &&
      bytes.length == 4 &&
      (bytes[0] == 10 ||
          bytes[0] == 192 && bytes[1] == 168 ||
          bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31 ||
          bytes[0] == 169 && bytes[1] == 254 ||
          bytes[0] == 127);
  if (!private ||
      uri == null ||
      !uri.hasPort ||
      uri.port < 1 ||
      uri.userInfo.isNotEmpty ||
      uri.path.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    throw const ApiError(
      'Введите локальный IPv4-адрес и порт, например 192.168.1.10:8844',
    );
  }
  final client = DotWarClient.network(uri);
  try {
    final health = await client.call('/health');
    if (health['service'] != 'DotWar' ||
        health['protocol'] != 1 ||
        health['lan'] != true) {
      throw const ApiError('Адрес не принадлежит игре в локальной сети');
    }
    final credentials = await client.call('/lan/session', {'name': name});
    client.token = credentials['token'] as String;
    return client;
  } catch (_) {
    client.close();
    rethrow;
  }
}
