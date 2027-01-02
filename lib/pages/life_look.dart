import '../ui.dart';

import '../core/renewals.dart';
import '../icons.dart';
import '../look.dart';

/// The icon and colour of a kind of renewal or document.
(Ico, Color) lifeLook(LifeKind k, Look l) => switch (k.id) {
  'car' => (Ico.car, l.hue('blue')),
  'bike' => (Ico.bike, l.hue('blue')),
  'puc' => (Ico.leaf, l.hue('teal')),
  'service' => (Ico.tool, l.hue('sky')),
  'rc' => (Ico.car, l.hue('sky')),
  'health' => (Ico.heart, l.hue('rose')),
  'life' => (Ico.shield, l.hue('rose')),
  'gym' => (Ico.gym, l.hue('orange')),
  'rent' => (Ico.key, l.hue('cyan')),
  'warranty' => (Ico.tool, l.hue('sand')),
  'net' => (Ico.wifi, l.hue('indigo')),
  'water' => (Ico.drop, l.hue('cyan')),
  'plan' => (Ico.star, l.hue('indigo')),
  'passport' || 'visa' => (Ico.globe, l.hue('mauve')),
  _ when k.isId => (Ico.doc, l.hue('mauve')),
  _ => (Ico.cal, l.hue('grey')),
};

/// The parts, for the switches and the bar.
(Ico, String, String) partLook(Part p) => switch (p) {
  Part.money => (Ico.wallet, 'Money', 'Payments, bills and plans'),
  Part.renewals => (Ico.cal, 'Renewals', 'Insurance, warranties and IDs that end'),
  Part.vehicle => (Ico.car, 'Vehicle', 'Kilometres, service and papers'),
  Part.documents => (Ico.doc, 'Documents', 'Bills, policies and IDs'),
};
