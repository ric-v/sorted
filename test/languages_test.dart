import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/core/languages.dart';
import 'package:sorted/core/parser.dart';

/// Made-up alerts in Indian languages, in the wording that banks use in English.
void main() {
  Alert read(String s, [String from = 'AX-SBIUPI-S']) => parse(false, 'Messages', from, s);

  test('Hindi: money out and in, balance, account and payee', () {
    var a = read('आपके खाते X1234 से रु. 450.50 डेबिट किए गए। UPI/609912340001। उपलब्ध शेष रु. 9,549.50 -SBI');
    expect((a.kind, a.out, a.paise, a.number, a.account), (Kind.payment, true, 45050, '1234', 'SBI'));
    expect(balance('आपके खाते X1234 से रु. 450.50 डेबिट किए गए। उपलब्ध शेष रु. 9,549.50', false), 954950);
    a = read('आपके खाते X1234 में ५,००० रुपये जमा किए गए।');
    expect((a.kind, a.out, a.paise, a.number), (Kind.payment, false, 500000, '1234'));
    a = read('आपके खाते X1234 से MEERA STORES को रु 120 भेजे गए, डेबिट 01-12-2026');
    expect((a.out, a.paise, a.payee), (true, 12000, 'MEERA STORES'));
    expect(read('आपके खाते संख्या XX1234 से रु 75 निकाले गए').number, '1234');
    // What you see is the message as it came.
    expect(a.text, contains('आपके खाते'));
  });

  test('other languages', () {
    for (final (s, out) in const [
      ('तुमच्या खात्यातून X1234 रु. 250 वजा झाले', true),
      ('તમારા ખાતા X1234 માંથી રૂ. 250 ડેબિટ થયા છે', true),
      ('ਤੁਹਾਡੇ ਖਾਤੇ X1234 ਵਿੱਚ ਰੁ. 250 ਜਮ੍ਹਾ ਹੋਏ', false),
      ('আপনার অ্যাকাউন্ট X1234 থেকে 250 টাকা ডেবিট হয়েছে', true),
      ('ଆପଣଙ୍କ ଖାତା X1234 ରେ ଟଙ୍କା 250 ଜମା ହୋଇଛି', false),
      ('உங்கள் கணக்கு X1234 இல் ரூ. 250 வரவு வைக்கப்பட்டது', false),
      ('మీ ఖాతా X1234 నుండి రూ. 250 డెబిట్ అయింది', true),
      ('ನಿಮ್ಮ ಖಾತೆ X1234 ಇಂದ ರೂ. 250 ಡೆಬಿಟ್ ಆಗಿದೆ', true),
      ('നിങ്ങളുടെ അക്കൗണ്ട് X1234 ൽ നിന്ന് രൂ. 250 ഡെബിറ്റ് ചെയ്തു', true),
    ]) {
      final a = read(s);
      expect((a.kind, a.out, a.paise, a.number), (Kind.payment, out, 25000, '1234'), reason: '$s\n${inEnglish(s)}');
    }
  });

  test('login codes and payments that did not happen are left out', () {
    for (final s in const ['123456 आपका ओटीपी है। रु 500 के लेनदेन के लिए। किसी से साझा न करें।', 'आपका सत्यापन कोड 123456 है', 'உங்கள் ஓடிபி 123456. ரூ 500', 'మీ ఓటీపీ 123456 రూ 500']) {
      expect((isLoginCode(s), read(s).why, read(s).text), (true, 'code', ''), reason: s);
    }
    expect(read('आपके खाते X1234 से रु 500 का UPI लेनदेन विफल हुआ').kind, Kind.drop);
    expect(read('आपके खाते X1234 से रु 500 कल डेबिट किया जाएगा').kind, Kind.drop);
  });

  test('English stays as it is', () => expect(inEnglish('Rs 5 debited'), 'Rs 5 debited'));
}
