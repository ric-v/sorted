// Banks also send alerts in Hindi and other Indian languages. Their few fixed words are put into English here, so that one set of rules reads them all.
//
// The words are those that bank texts use. They have not been compared with real alerts of every bank.

const _in = '\u0900-\u0DFF\u200C\u200D';
final _any = RegExp('[\u0900-\u0DFF]'), _digits = RegExp('[\u0966-\u096F\u09E6-\u09EF\u0A66-\u0A6F\u0AE6-\u0AEF\u0B66-\u0B6F\u0BE6-\u0BEF\u0C66-\u0C6F\u0CE6-\u0CEF\u0D66-\u0D6F]');

/// Beginnings of words in Hindi, Marathi, Gujarati, Punjabi, Bengali, Odia, Tamil, Telugu, Kannada and Malayalam. Endings differ by grammar and are left out.
final _words = [
  for (final (en, stems) in const [
    ('OTP', 'ओटीपी|ઓટીપી|ਓਟੀਪੀ|ওটিপি|ଓଟିପି|ஓடிபி|ஓ\\.டி\\.பி|ఓటీపీ|ಒಟಿಪಿ|ഒടിപി|ഒറ്റിപി'),
    ('password', 'पासवर्ड|પાસવર્ડ|ਪਾਸਵਰਡ|পাসওয়ার্ড|ପାସୱାର୍ଡ|கடவுச்சொல்|పాస్‌?వర్డ్|ಪಾಸ್‌?ವರ್ಡ್|പാസ്‌?വേഡ്'),
    ('verification code', '(?:सत्यापन )?कोड|કોડ|ਕੋਡ|কোড|କୋଡ|குறியீடு|కోడ్|ಕೋಡ್|കോഡ്'),
    ('credit card', 'क्रेडिट कार्ड|ક્રેડિટ કાર્ડ|ਕ੍ਰੈਡਿਟ ਕਾਰਡ|ক্রেডিট কার্ড|କ୍ରେଡିଟ କାର୍ଡ|கிரெடிட் கார்டு?|క్రెడిట్ కార్డ్?|ಕ್ರೆಡಿಟ್ ಕಾರ್ಡ್?|ക്രെഡിറ്റ് കാർഡ്'),
    ('debit card', 'डेबिट कार्ड|ડેબિટ કાર્ડ|ਡੈਬਿਟ ਕਾਰਡ|ডেবিট কার্ড|ଡେବିଟ କାର୍ଡ|டெபிட் கார்டு?|డెబిట్ కార్డ్?|ಡೆಬಿಟ್ ಕಾರ್ಡ್?|ഡെബിറ്റ് കാർഡ്'),
    ('failed', 'असफल|विफल|अस्वीकृत|अस्वीकार|अयशस्वी|નિષ્ફળ|ਅਸਫਲ|ব্যর্থ|ବିଫଳ|தோல்வி|விఫల|విఫల|ವಿಫಲ|പരാജയ'),
    ('scheduled', '(?:किया|किए|काटा|काटे|हो) ?(?:जाएगा|जायेगा|जाएंगे|जायेंगे)|होगा|होंगे|केले जाईल|થશે|ਹੋਵੇਗਾ|করা হবে|செய்யப்படும்|చేయబడుతుంది|ಮಾಡಲಾಗುವುದು'),
    ('is due', 'देय|થવાપાત્ર|ਦੇਣਯੋਗ|বকেয়া|ଦେୟ|நிலுவை|బకాయి|ಬಾಕಿ ಇದೆ'),
    ('has requested', 'अनुरोध किया'),
    ('offer', 'ऑफर|ऑफ़र|छूट|ઓફર|ਪੇਸ਼ਕਸ਼|অফার|சலுகை|ఆఫర్|ಆಫರ್|ഓഫർ'),
    ('refund', 'रिफंड|वापसी|રિફંડ|ਰਿਫੰਡ|রিফান্ড|திருப்பி|రీఫండ్|ರಿಫಂಡ್|റീഫണ്ട്'),
    ('available', 'उपलब्ध|ઉપલબ્ધ|ਉਪਲਬਧ|উপলব্ধ|ଉପଲବ୍ଧ|கிடைக்கும்|అందుబాటు|ಲಭ್ಯ|ലഭ്യ'),
    ('limit', 'लिमिट|सीमा|લિમિટ|ਲਿਮਿਟ|লিমিট|லிமிட்|లిమిట్|ಮಿತಿ|പരിധി'),
    ('balance', 'शेष|बैलेंस|बॅलन्स|शिल्लक|બેલેન્સ|સિલક|બાકી|ਬੈਲੇਂਸ|ਬਕਾਇਆ|ব্যালেন্স|ব্যালান্স|ବାଲାନ୍ସ|ବ୍ୟାଲେନ୍ସ|இருப்பு|பேலன்ஸ்|బ్యాలెన్స్|నిల్వ|ಬ್ಯಾಲೆನ್ಸ್|ಶಿಲ್ಕು|ബാലൻസ്'),
    ('debited', 'डेबिट|निकाल|निकासी|काट|कट|वजा|काढ|खर्च|ડેબિટ|ઉપાડ|કપા|ਡੈਬਿਟ|ਕਢਵਾ|ਕੱਟ|ডেবিট|কাটা|তোলা|ଡେବିଟ|କଟା|டெபிட்|பற்று|எடுக்கப்பட்ட|డెబిట్|విత్‌?డ్రా|ಡೆಬಿಟ್|ಕಡಿತ|ഡെബിറ്റ്|പിൻവലി'),
    ('credited', 'क्रेडिट|जमा|प्राप्त|ક્રેડિટ|જમા|ਕ੍ਰੈਡਿਟ|ਜਮ੍ਹਾ|ਜਮ੍ਹਾਂ|ক্রেডিট|জমা|କ୍ରେଡିଟ|ଜମା|கிரெடிட்|வரவு|క్రెడిట్|జమ|ಕ್ರೆಡಿಟ್|ಜಮಾ|ക്രെഡിറ്റ്|നിക്ഷേപി'),
    ('a/c', 'खात|अकाउंट|ખાત|એકાઉન્ટ|ਖਾਤ|অ্যাকাউন্ট|একাউন্ট|হিসাব|ଖାତା|ଆକାଉଣ୍ଟ|கணக்க|கணக்கு|ఖాతా|ఖాత|ಖಾತೆ|അക്കൗണ്ട'),
    ('no', 'संख्या|नंबर|क्रमांक|નંબર|ਨੰਬਰ|নম্বর|ନମ୍ବର|எண்|సంఖ్య|నంబర్|ಸಂಖ್ಯೆ|നമ്പർ'),
    ('ATM', 'एटीएम|એટીએમ|ਏਟੀਐਮ|এটিএম|ଏଟିଏମ|ஏடிஎம்|ఏటీఎం|ಎಟಿಎಂ|എടിഎം'),
    ('UPI', 'यूपीआई|युपीआय|યુપીઆઈ|ਯੂਪੀਆਈ|ইউপিআই|ୟୁପିଆଇ|யுபிஐ|యూపీఐ|ಯುಪಿಐ|യുപിഐ'),
    ('card', 'कार्ड|કાર્ડ|ਕਾਰਡ|কার্ড|କାର୍ଡ|கார்ட|కార్డ|ಕಾರ್ಡ|കാർഡ'),
    ('bank', 'बैंक|बँक|બેંક|બેન્ક|ਬੈਂਕ|ব্যাংক|ব্যাঙ্ক|ବ୍ୟାଙ୍କ|வங்கி|பேங்க்|బ్యాంక|ಬ್ಯಾಂಕ|ബാങ്ക'),
    ('your', 'आपक|आपके|आपल्या|तुमच्या|તમાર|આપના|ਤੁਹਾਡ|আপনার|ଆପଣଙ୍କ|உங்கள்|ನಿಮ್ಮ|നിങ്ങളുടെ|താങ്കളുടെ|మీ(?=\\s)'),
  ])
    (en, RegExp('(?<![$_in])(?:$stems)[$_in]*')),
];
final _rupees = RegExp('(?<![$_in])(?:रु|रू|₹|રૂ|ਰੁ|টাকা|ଟଙ୍କା|ரூ|రూ|ರೂ|രൂ)[$_in]*\\.?');

/// "MEERA STORES को" and "MEERA STORES से": the name comes first, in Latin letters.
final _to = RegExp(r'((?:[A-Za-z][A-Za-z&.]*[ ]){0,4}[A-Za-z][A-Za-z&.]+) (?:को|ને|ਨੂੰ|কে|ଙ୍କୁ)(?=[\s,.;]|$)'), _from = RegExp(r'((?:[A-Za-z][A-Za-z&.]*[ ]){0,4}[A-Za-z][A-Za-z&.]+) (?:से|થી|ਤੋਂ|থেকে|ରୁ)(?=[\s,.;]|$)');

/// The words of an alert that decide what it is, in English. Text without Indian letters stays as it is.
String inEnglish(String s) {
  if (!_any.hasMatch(s)) return s;
  var t = s.replaceAll('।', '. ').replaceAllMapped(_digits, (m) => '${m[0]!.codeUnitAt(0) - 0x66 & 0x7f & 0xf}');
  t = t.replaceAllMapped(_to, (m) => ' to ${m[1]} , ').replaceAllMapped(_from, (m) => ' from ${m[1]} , ');
  t = t.replaceAllMapped(_rupees, (m) => RegExp(r'^\s*\d').hasMatch(t.substring(m.end)) ? ' Rs ' : ' rupees ');
  for (final (en, p) in _words) {
    t = t.replaceAll(p, ' $en ');
  }
  // What is left says nothing to the rules, but it keeps two numbers apart.
  return t.replaceAllMapped(RegExp('(\\d)\\s*[$_in][$_in\\s]*(?=\\d)'), (m) => '${m[1]} , ').replaceAll(RegExp('[$_in।]+'), ' ').replaceAll(RegExp(r'[ \t]+'), ' ').trim();
}
