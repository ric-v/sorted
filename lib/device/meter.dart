import '../book.dart';
import '../core/json.dart';
import '../vehicle.dart';
import '../words.dart';
import 'device.dart';
import 'notices.dart';

// The question after filling up: what does the meter say? It is answered in the notification itself.

String meterTag(String id) => 'meter:$id';

/// The fill that belongs to a payment, and its vehicle.
(Vehicle, Fill)? fillIn(Book b, String id) {
  for (final v in b.vehicles) {
    final f = v.fills.where((f) => f.id == id || f.e?.id == id || f.e?.alert?.id == id).firstOrNull;
    if (f != null) return (v, f);
  }
  return null;
}

Json _button(String label, String id, String does) => {'label': label, 'id': id, 'does': does};

/// Asks after a payment for fuel, or asks again when the number was [wrong]. Null when there is nothing to ask.
Notice? askMeter(Book b, String id, {String wrong = ''}) {
  final x = fillIn(b, id);
  if (x == null || x.$2.said || x.$2.x['skip'] == true) return null;
  final (v, f) = x;
  final near = v.kmNow ?? v.meter?.km;
  return Notice(
    tag: meterTag(id),
    channel: 'meter',
    name: 'Kilometres after filling up',
    title: '${r0(f.paise)}${f.place.isEmpty ? '' : ' at ${f.place}'}',
    text: wrong.isNotEmpty ? wrong : b.vehicles.length > 1 ? '${v.name}: what does the meter say?' : 'What does the meter say?',
    plain: wrong.isNotEmpty ? 'Please check the number' : 'What does the meter say?',
    page: 'fill:$id',
    once: wrong.isEmpty,
    buttons: [
      {..._button('Type the km', id, 'km'), 'hint': near == null ? 'Kilometres on the meter' : 'About ${number((near / 10).round() * 10)}'},
      _button('Skip', id, 'skip'),
      _button('Stop asking', id, 'stop'),
    ],
  );
}

/// What the number came to.
Notice? meterSaid(Book b, String id) {
  final x = fillIn(b, id);
  if (x == null || !x.$2.said) return null;
  final (v, f) = x;
  final s = v.stretches.where((s) => s.id == f.id).firstOrNull, priced = v.priceOn(f.day) > 0;
  final (title, text) = !f.full
      ? ('Saved as a part fill', 'It counts with the next full tank.')
      : s != null
      ? ('${one(s.far)} km a ${v.unit}', '${kms(s.km)} on ${much(s.litres)} ${v.unit == 'kg' ? 'kg' : '${v.unit}s'}')
      : ('${kms(f.km)} saved', priced ? 'After the next full tank you see how far a ${v.unit} takes you.' : 'Tap to add the price of a ${v.unit}.');
  return Notice(
    tag: meterTag(id), channel: 'meter', name: 'Kilometres after filling up', title: title, text: text, plain: 'The kilometres are saved', page: 'fill:$id', once: true,
    buttons: [f.full ? _button('Not full', id, 'part') : _button('It was full', id, 'full'), _button('Undo', id, 'undo')],
  );
}

/// Does what was answered, and says what shows next. Null takes the notification away. [book] reads the data as it is after a change.
Future<Notice?> meterAnswer(Device d, Book Function() book, String id, String does, String text) async {
  final b = book(), x = fillIn(b, id);
  if (x == null) return null;
  final (v, f) = x;
  final key = '$kmPref${f.id}';
  Future<void> service() async {
    for (final e in serviceReminders(book()).entries) {
      await d.pref(e.key, e.value);
    }
  }

  switch (does) {
    case 'km':
      final n = kmOf(text), wrong = n == null ? 'There was no number in that. Type the kilometres on the meter.' : v.wrongKm(n, f.day, but: f.id);
      if (wrong.isNotEmpty) return askMeter(b, id, wrong: wrong);
      final price = v.priceOn(f.day);
      if (!await d.pref(key, {...f.x, 'car': v.id, 'km': plain(n!), 'full': true, if (price > 0) 'price': plain(price)})) return askMeter(b, id, wrong: 'That could not be saved. Try again.');
      await service();
      return meterSaid(book(), id);
    case 'part' || 'full':
      await d.pref(key, {...f.x, 'full': does == 'full'});
      return meterSaid(book(), id);
    case 'undo':
      await d.pref(key, null);
      await service();
      return askMeter(book(), id);
    case 'skip':
      await d.pref(key, {...f.x, 'car': v.id, 'skip': true});
    case 'stop':
      await d.ask('option', ['meter', false]);
  }
  return null;
}
