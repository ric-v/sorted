import 'package:flutter/foundation.dart';

import '../core/home_sums.dart' show OurHome;
import '../core/imports.dart' show Import;
import '../core/json.dart';
import '../core/invest.dart' show Report;
import '../core/statement.dart' show Statement;
import '../core/tables.dart' show StatementProblem;

typedef Picked = ({String name, Uint8List bytes});

/// Where a home file is, and what is in it. [at] is empty for one that was sent.
typedef HomePlace = ({String at, String where, Uint8List bytes});

/// [open] also stands for a phone without any lock, and [refused] for one that was not opened.
enum Unlocked { open, noLock, refused }

/// What a backup has in it, and how much of that is new here.
class Found {
  const Found({this.text = '', this.papers = const {}, this.files = const {}, this.receipts = const {}, this.made = 0, this.payments = 0, this.renewals = 0, this.fresh = 0, this.newPapers = 0});
  final String text;
  final Json papers;
  final Map<String, Uint8List> files, receipts;
  final int made, payments, renewals, fresh, newPapers;
}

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

  /// Puts a gap in an account aside, or asks about it again when [on] is false.
  Future<void> leaveGap(String key, [bool on = true]);
  Future<bool> category(String name);

  /// Gives payments of one category another one. [rows] holds each payment as it is now, by id.
  Future<bool> moveCategory(String from, String to, Map<String, Json> rows);
  /// Two names are one account. Its payments, balance and digits move to [into].
  Future<bool> joinAccount(String from, String into);
  Future<bool> setBalance(String account, int paise);
  Future<void> markSorted(String id);
  Future<int> similar(String id);

  /// Says that payments moved between your own accounts, or did not. Returns how many others went along. With a [name], payments with it follow, now and later.
  Future<int> own(List<String> ids, bool on, {String name = ''});

  /// Two payments of the same sum are no transfer.
  Future<void> notPair(String out, String into);
  Future<void> undoOwn();
  Future<void> undoSimilar();
  Future<void> keepSimilar();

  // ---- The data file ----
  /// Opens your finance.json, or makes a new one when [make] is set.
  Future<void> chooseFile({bool make = false});
  Future<void> loadUpdate();

  /// Makes an empty finance.json, for someone who has none.
  Future<void> startFresh();

  /// Files that another app shared with this one, until they are asked for.
  Future<List<Picked>> offered() async => const [];

  // ---- Statements ----
  /// Lets you choose bank or card statements. They are read here and not kept.
  Future<List<Picked>> pickStatements();

  /// Adds the payments of a statement to an account. Null when it could not be saved.
  /// Takes out holdings that are really a list of trades.
  Future<Import?> dropTrades();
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

  // ---- Documents. They stay on this device, apart from the data file. ----
  /// Can keep documents. What it keeps is in state['papers'], by id.
  bool get keepsPapers => false;
  bool get hasCamera => false;

  /// Asks for a fingerprint, or the screen lock, before an ID shows.
  bool get locks => false;

  /// Can also keep a copy of the documents in a file somewhere else, such as in Google Drive. How that goes is in state['paperCopy'].
  bool get copiesPapers => false;

  /// Takes a photo. Null when it was called off.
  Future<Picked?> photograph() async => null;

  /// Lets you choose a picture or PDF.
  Future<Picked?> pickPaper() async => null;

  /// The text of a picture or PDF, read on this device. Empty when there is no reader for it. Throws a [StatementProblem] when a password is needed.
  Future<List<String>> linesOfPaper(Uint8List bytes, String password) async => const [];

  /// Saves a document. New [pages] go behind those it has.
  Future<bool> keepPaper(String id, Json paper, [List<Picked> pages = const []]) async => false;
  Future<void> dropPaper(String id) async {}

  /// A page of a document: a picture or a PDF. Null when it is gone.
  Future<Uint8List?> paperPage(String name) async => null;
  Future<Unlocked> unlock(String why) async => Unlocked.open;
  Future<bool> share(List<Picked> files) async => false;

  /// Saves a file where you choose. False when it was called off or did not work.
  Future<bool> saveFile(Picked f) => share([f]);

  /// Switches the copy on, after you choose its place, or off. The file that is there stays.
  Future<void> copyPapers(bool on) async {}

  /// Brings the documents of a copy back. Those that are here already stay.
  Future<void> bringPapers() async {}

  // ---- The backup: all of it in one file that only a password opens ----
  /// Can write one by itself. How that goes is in state['backup'].
  bool get backsUp => false;

  /// The password of the next backup. Only what it turns into is kept.
  Future<void> backupPassword(String password) async {}

  /// Lets you choose where it is kept, and makes the first one there.
  Future<void> backupPlace() async {}
  Future<void> backupWeekly(bool on) async {}

  /// Makes one now. False when it is worth trying again.
  Future<bool> backUp() async => true;

  /// Forgets the password and the place. The file that is there stays.
  Future<void> stopBackup() async {}
  Future<Uint8List?> pickBackup() async => null;

  /// Opens a backup and compares it with what is here. Changes nothing.
  Future<Found> lookIn(Uint8List data, String password) async => const Found();

  /// Adds what it has. Nothing here is deleted. False when it could not be saved.
  Future<bool> bringBack(Found f) async => false;

  // ---- A home for two: one locked file that two phones share ----
  /// Can have one. How it stands is in state['ours'].
  bool get sharesHome => false;

  /// Starts a home, in a cloud folder or to be sent by hand. Returns what went wrong, a space when it was called off, or empty.
  Future<String> homeStart({required String name, required String mine, required String other, required bool cloud}) async => '';

  /// Lets you choose the file of a home, to join it. Null when it was called off.
  Future<HomePlace?> homeFind({required bool cloud}) async => null;
  Future<OurHome> homeLook(Uint8List file, String code) => throw UnimplementedError();
  Future<String> homeJoin(HomePlace place, String code, {required String me, required String name}) async => '';
  Future<bool> syncHome() async => true;
  Future<bool> homeSet(String key, Object? value) async => false;
  Future<bool> homeSend() async => false;
  Future<String> homeTake(Uint8List file) async => '';
  Future<String> homeNewCode() async => '';
  Future<void> homeCodeDone() async {}
  Future<String> homeUnlock(String code, [Uint8List? file]) async => '';
  Future<void> homeLeave() async {}
  Future<void> homeEnd({bool send = false}) async {}

  // ---- Small things to remember, such as the look ----
  Future<String?> note(String k);
  Future<void> setNote(String k, String v);

  /// Something only this device can do, such as opening a settings page.
  Future<dynamic> ask(String what, [List<Object?> args = const []]) async => null;

  /// The page that a notification asked for, or empty.
  Future<String> wanted() async => '';
}

const newCategoryLimit = 40;
