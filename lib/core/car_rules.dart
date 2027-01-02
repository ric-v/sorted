import 'json.dart';

// Rules about vehicles in India that change now and then, in one place.

/// When these were last compared with their source.
const carRulesChecked = '2027-01-02';

/// How long a PUC certificate lasts that is made on [day], in months, and what that goes by. Private vehicles.
///
/// Central Motor Vehicles (Sixteenth Amendment) Rules, 2026, G.S.R. 991(E): BS-VI up to six years old 3 years, up to ten years 1 year, older 6 months. BS-IV 6 months. BS-I to BS-III 3 months.
/// Electric vehicles need none: 0.
({int months, String why}) pucFor(String registered, String day, {bool electric = false}) {
  if (electric) return (months: 0, why: 'An electric vehicle needs no PUC certificate');
  if (registered.isEmpty) return (months: 12, why: '');
  // Only BS-VI vehicles can be registered since April 2020, BS-IV since April 2017 in the whole country.
  if (registered.compareTo('2020-04-01') >= 0) {
    if (day.compareTo(addMonths(registered, 72, int.parse(registered.substring(8)))) <= 0) return (months: 36, why: 'for a private BS-VI vehicle up to six years old');
    if (day.compareTo(addMonths(registered, 120, int.parse(registered.substring(8)))) <= 0) return (months: 12, why: 'for a BS-VI vehicle of six to ten years');
    return (months: 6, why: 'for a BS-VI vehicle older than ten years');
  }
  if (registered.compareTo('2017-04-01') >= 0) return (months: 6, why: 'for a BS-IV vehicle');
  return (months: registered.compareTo('2010-04-01') >= 0 ? 6 : 3, why: registered.compareTo('2010-04-01') >= 0 ? 'for a BS-IV vehicle. With BS-III on the RC it is three months' : 'for a BS-III or older vehicle');
}

/// A private vehicle is registered for 15 years from its first registration.
String registeredUntil(String registered) => registered.isEmpty ? '' : dayOf(dayNumber(addMonths(registered, 180, int.parse(registered.substring(8)))) - 1);

/// The yearly FASTag pass for private cars on national highways.
const passPrice = 3075, passTrips = 200, passUntil = '2027-03-31';

const emergency = '112', highwayHelp = '1033';
