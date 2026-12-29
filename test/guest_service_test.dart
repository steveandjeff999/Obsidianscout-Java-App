import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:obsidianscout_app/services/guest_service.dart';

import 'support/guest_fakes.dart';

void main() {
  late FakeGuestServer server;
  late MemoryGuestStorage storage;
  late GuestService service;
  final address = GuestLinkAddress.parse('https://scout.example/guest#$guestToken')!;

  GuestService newService() => GuestService(client: MockClient(server.handle), storage: storage);

  setUp(() {
    server = FakeGuestServer();
    storage = MemoryGuestStorage();
    service = newService();
  });

  test('only accepts guest links, and plain HTTP only for local servers', () {
    expect(address.serverUrl, 'https://scout.example');
    expect(GuestLinkAddress.parse(' https://scout.example:8443/guest/#$guestToken ')!.host, 'scout.example:8443');
    expect(GuestLinkAddress.parse('http://192.168.1.20:8080/guest#$guestToken'), isNotNull);
    expect(GuestLinkAddress.parse('http://localhost:8080/guest#$guestToken'), isNotNull);
    for (final bad in [
      '',
      'hello',
      guestToken,
      'http://scout.example/guest#$guestToken',
      'http://10.evil.example/guest#$guestToken',
      'https://scout.example/login#$guestToken',
      'https://scout.example/guest',
      'https://scout.example/guest#short',
      'https://scout.example@evil.example/guest#$guestToken',
      'javascript:alert(1)',
    ]) {
      expect(GuestLinkAddress.parse(bad), isNull, reason: bad);
    }
    expect(address.browserUri('graphs').toString(), 'https://scout.example/guest?page=graphs#$guestToken');
  });

  test('asks for the PIN, then opens', () async {
    server.pin = '123456';
    expect(await service.open(address), isFalse);
    expect(service.isOpen, isFalse);
    await expectLater(service.open(address, pin: '000000'), throwsA(isA<GuestException>()));
    expect(await service.open(address, pin: '123456'), isTrue);
    expect(service.info!.teamNumber, 5454);
  });

  test('sends nothing that identifies the device or an account', () async {
    await service.open(address);
    await service.load('teams?eventKey=2026test');
    for (final request in server.requests) {
      expect(request.url.path, startsWith('/api/guest/'));
      final names = request.headers.keys.map((k) => k.toLowerCase()).toSet();
      expect(names.difference({'accept', 'content-type', 'x-requested-with', 'x-mobile-app', 'authorization'}), isEmpty);
    }
    expect(server.requests.last.headers['Authorization'], 'Guest session-1');
  });

  test('keeps entries while offline and sends each once with the same id', () async {
    await service.open(address);
    server.offline = true;
    expect(await service.save('match', [{'targetTeamNumber': 1}]), isFalse);
    final id = service.entries.single.id;

    // The app is closed and opened again.
    service = newService();
    expect(await service.restore(), isTrue);
    expect(service.entries.single.id, id);

    server.offline = false;
    await service.sendWaiting();
    expect(service.entries, isEmpty);
    final (path, clientId, data) = server.saved.single;
    expect((path, clientId), ('scouting', id));
    expect(data, {'targetTeamNumber': 1});
  });

  test('entries saved while others are being sent go too', () async {
    await service.open(address);
    final results = await Future.wait([
      service.save('match', [{'targetTeamNumber': 1}]),
      service.save('pit', [{'targetTeamNumber': 2}]),
      service.save('qual', [{'targetTeamNumber': 3}, {'targetTeamNumber': 4}]),
    ]);
    expect(results, everyElement(isTrue));
    expect(service.entries, isEmpty);
    expect(server.saved.map((s) => s.$1), ['scouting', 'pit-scouting', 'qual-scouting', 'qual-scouting']);
  });

  test('opens the link again by itself when the session ran out', () async {
    await service.open(address);
    server.endSessions();
    expect(await service.save('match', [{'targetTeamNumber': 1}]), isTrue);
    expect(service.status, GuestStatus.ok);
  });

  test('a link with a PIN waits for it after the session ran out', () async {
    server.pin = '123456';
    await service.open(address, pin: '123456');
    server.endSessions();
    expect(await service.save('match', [{'targetTeamNumber': 1}]), isFalse);
    expect(service.status, GuestStatus.pinNeeded);
    expect(service.entries.single.problem, isNull);
    await service.open(address, pin: '123456');
    await service.sendWaiting();
    expect(service.entries, isEmpty);
    expect(service.status, GuestStatus.ok);
  });

  test('a link that ended or is full keeps its entries', () async {
    await service.open(address);
    server.refuse = (410, 'GUEST_LINK_GONE');
    expect(await service.save('match', [{'targetTeamNumber': 1}]), isFalse);
    expect(service.status, GuestStatus.gone);
    server.refuse = (403, 'GUEST_LINK_FULL');
    await service.sendWaiting();
    expect(service.status, GuestStatus.full);
    expect(service.entries.single.problem, isNull);
    server.refuse = null;
    await service.sendWaiting();
    expect(service.entries, isEmpty);
    expect(service.status, GuestStatus.ok, reason: 'it took an entry');
  });

  test('a link that expired with its session shows as ended', () async {
    await service.open(address);
    server.endSessions();
    server.gone = true;
    expect(await service.save('match', [{'targetTeamNumber': 1}]), isFalse);
    expect(service.status, GuestStatus.gone);
    expect(service.entries.single.problem, isNull);
  });

  test("an entry the server won't take is kept but doesn't hold up the others", () async {
    await service.open(address);
    server.refuseTeam = 1;
    await service.save('match', [{'targetTeamNumber': 1}, {'targetTeamNumber': 2}]);
    expect(server.saved.single.$3, {'targetTeamNumber': 2});
    expect(service.entries.single.problem, isNotNull);
    expect(service.hasWaiting, isFalse);
  });

  test("a venue's sign-in page doesn't count as the server refusing or taking an entry", () async {
    await service.open(address);
    for (final page in [http.Response('<html>Sign in</html>', 200), http.Response('<html>no</html>', 400), http.Response('', 302)]) {
      server.answer = page;
      await service.save('match', [{'targetTeamNumber': 1}]);
      expect(service.entries.every((e) => e.problem == null), isTrue);
    }
    expect(service.entries, hasLength(3));
  });

  test('QR-only links never upload', () async {
    server.qrOnly = true;
    await service.open(address);
    final before = server.requests.length;
    expect(await service.save('match', [{'targetTeamNumber': 1}]), isFalse);
    expect(server.requests, hasLength(before));
  });

  test('shows the saved forms without a connection', () async {
    await service.open(address);
    final online = await service.load('config');
    server.offline = true;
    expect(await service.load('config'), online);
    await expectLater(service.load('events'), throwsA(isA<GuestException>()));
  });

  test('exit deletes everything of the link', () async {
    await service.open(address);
    server.offline = true;
    await service.save('match', [{'targetTeamNumber': 1}]);
    await service.writeDraft('match', {'team': 1});
    await service.exit();
    expect(service.isOpen, isFalse);
    expect(storage.link, isNull);
    expect(storage.values, isEmpty);
    expect(await newService().restore(), isFalse);
  });

  test('QR codes carry the guest mark, also inside an alliance', () async {
    await service.open(address);
    final marked = service.markForQr({'type': 'qual-alliance', 'entries': [{'targetTeamNumber': 1}]});
    expect(marked['guest'], true);
    expect(marked['guestLinkId'], 'link-1');
    expect((marked['entries'] as List).single, {'targetTeamNumber': 1, 'guest': true, 'guestLinkId': 'link-1'});
    expect(jsonEncode(marked), isNot(contains(guestToken)));
  });
}
