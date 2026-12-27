import 'package:flutter/foundation.dart';

import '../core/imports.dart' show Import;
import '../core/json.dart';
import '../core/invest.dart' show Report;
import '../core/statement.dart' show Statement;

typedef Picked = ({String name, Uint8List bytes});

/// What the screens need from the device: the data, ways to change it, and what the device itself can do.
///
/// On Android the app's own capture service keeps the data. Everywhere else [LocalDevice] does.
abstract class Device extends ChangeNotifier {
  /// The ledger with what the device knows about itself, and the history read from finance.json.
  Json state = {};
  Json? history;

  /// Reads payment alerts and bank SMS by itself.
  bool get captures => false;

  /// Can keep one file somewhere else up to date, such as in a Google Drive folder.
  bool get linksFile => false;
  bool get hasReceipts => false;

  Future<void> open();
  Future<void> resumed() async {}

  // ---- Changes. They return false when nothing could be saved. ----
  Future<bool> edit(String id, Json changes, {bool remember = false});
  Future<bool> add(Json entry);
  Future<bool> limit(Json line);
  Future<bool> pref(String id, dynamic value);
  Future<bool> bill(Json b);
  Future<void> billDone(String key, String due);
  Future<bool> category(String name);

  /// Gives payments of one category another one. [rows] holds each payment as it is now, by id.
  Future<bool> moveCategory(String from, String to, Map<String, Json> rows);
  /// Two names are one account. Its payments, balance and digits move to [into].
  Future<bool> joinAccount(String from, String into);
  Future<void> markSorted(String id);
  Future<int> similar(String id);
  Future<void> undoSimilar();
  Future<void> keepSimilar();

  // ---- The data file ----
  /// Opens your finance.json, or makes a new one when [make] is set.
  Future<void> chooseFile({bool make = false});
  Future<void> loadUpdate();

  /// Makes an empty finance.json, for someone who has none.
  Future<void> startFresh();

  // ---- Statements ----
  /// Lets you choose bank or card statements. They are read here and not kept.
  Future<List<Picked>> pickStatements();

  /// Adds the payments of a statement to an account. Null when it could not be saved.
  Future<Import?> addStatement(Statement s, String account, bool card);

  /// Adds what an investment report says. [source] is whose report it is, and [year] the financial year when it does not say so.
  Future<Import?> addReport(Report r, String source, {String year = ''});
  Future<bool> undoStatement(Import r);

  // ---- Prices from the internet, only when asked for ----
  bool get canFetch => false;

  /// Gets today's values of the funds you hold and the prices of gold and silver, and of coins where that is on. Returns what went wrong, or empty.
  ///
  /// [metals] and [coin] ask for the price of something you are about to add.
  Future<String> fetchValues({bool metals = false, String coin = ''}) async => '';

  /// Whether that happens by itself once a day while the app is used. Kept on this device alone.
  Future<void> fetchDaily(bool on) async {}

  /// Whether the prices of coins are fetched too. They come from another place, so this is a choice of its own.
  Future<void> fetchCoins(bool on) async {}

  /// Saves all data as a separate file, or an earlier version when a name is given.
  Future<void> saveCopy([String name = '']);
  Future<List<String>> copies();
  Future<void> sync();

  // ---- Small things to remember, such as the look ----
  Future<String?> note(String k);
  Future<void> setNote(String k, String v);

  /// Something only this device can do, such as opening a settings page.
  Future<dynamic> ask(String what, [List<Object?> args = const []]) async => null;

  /// The page that a notification asked for, or empty.
  Future<String> wanted() async => '';
}

const newCategoryLimit = 40;
