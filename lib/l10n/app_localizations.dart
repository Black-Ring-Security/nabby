import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'Nabby'**
  String get appName;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @homeSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search hosts or enter user@host'**
  String get homeSearchHint;

  /// No description provided for @newHost.
  ///
  /// In en, this message translates to:
  /// **'New host'**
  String get newHost;

  /// No description provided for @noHosts.
  ///
  /// In en, this message translates to:
  /// **'Save your first host'**
  String get noHosts;

  /// No description provided for @noHostsHelp.
  ///
  /// In en, this message translates to:
  /// **'Add an SSH connection to open a terminal or browse files with SFTP.'**
  String get noHostsHelp;

  /// No description provided for @androidShell.
  ///
  /// In en, this message translates to:
  /// **'Android shell'**
  String get androidShell;

  /// No description provided for @ubuntuLabel.
  ///
  /// In en, this message translates to:
  /// **'Ubuntu'**
  String get ubuntuLabel;

  /// No description provided for @noFavorites.
  ///
  /// In en, this message translates to:
  /// **'Star a host to find it here.'**
  String get noFavorites;

  /// No description provided for @noRecent.
  ///
  /// In en, this message translates to:
  /// **'Hosts you connect to will appear here.'**
  String get noRecent;

  /// No description provided for @favorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get favorites;

  /// No description provided for @recent.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get recent;

  /// No description provided for @ungrouped.
  ///
  /// In en, this message translates to:
  /// **'Ungrouped'**
  String get ungrouped;

  /// No description provided for @openTabs.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 open tab} other{{count} open tabs}}'**
  String openTabs(int count);

  /// No description provided for @connectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} connected'**
  String connectedCount(int count);

  /// No description provided for @connect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connect;

  /// No description provided for @openSftp.
  ///
  /// In en, this message translates to:
  /// **'Open SFTP'**
  String get openSftp;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @addFavorite.
  ///
  /// In en, this message translates to:
  /// **'Add to favorites'**
  String get addFavorite;

  /// No description provided for @removeFavorite.
  ///
  /// In en, this message translates to:
  /// **'Remove favorite'**
  String get removeFavorite;

  /// No description provided for @duplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get duplicate;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @lockedTitle.
  ///
  /// In en, this message translates to:
  /// **'Nabby is locked'**
  String get lockedTitle;

  /// No description provided for @lockedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Unlock with your fingerprint, face or device PIN.'**
  String get lockedSubtitle;

  /// No description provided for @unlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlock;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get languageSystem;

  /// No description provided for @security.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get security;

  /// No description provided for @appLock.
  ///
  /// In en, this message translates to:
  /// **'App lock'**
  String get appLock;

  /// No description provided for @appLockSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Unlock with biometrics or your device PIN. Blocks screenshots and hides recent app previews.'**
  String get appLockSubtitle;

  /// No description provided for @appLockUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Set up a screen lock on this device to use app lock'**
  String get appLockUnsupported;

  /// No description provided for @sftpFiles.
  ///
  /// In en, this message translates to:
  /// **'SFTP files'**
  String get sftpFiles;

  /// No description provided for @paste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get paste;

  /// No description provided for @copySelection.
  ///
  /// In en, this message translates to:
  /// **'Copy selection'**
  String get copySelection;

  /// No description provided for @selectText.
  ///
  /// In en, this message translates to:
  /// **'Select text'**
  String get selectText;

  /// No description provided for @selectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get selectAll;

  /// No description provided for @showKeyboard.
  ///
  /// In en, this message translates to:
  /// **'Show keyboard'**
  String get showKeyboard;

  /// No description provided for @biggerFont.
  ///
  /// In en, this message translates to:
  /// **'Bigger font'**
  String get biggerFont;

  /// No description provided for @smallerFont.
  ///
  /// In en, this message translates to:
  /// **'Smaller font'**
  String get smallerFont;

  /// No description provided for @toggleExtraKeys.
  ///
  /// In en, this message translates to:
  /// **'Toggle extra keys'**
  String get toggleExtraKeys;

  /// No description provided for @addPortForward.
  ///
  /// In en, this message translates to:
  /// **'Add port forward'**
  String get addPortForward;

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @reconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get reconnect;

  /// No description provided for @duplicateTab.
  ///
  /// In en, this message translates to:
  /// **'Duplicate tab'**
  String get duplicateTab;

  /// No description provided for @closeTab.
  ///
  /// In en, this message translates to:
  /// **'Close tab'**
  String get closeTab;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @replace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get replace;

  /// No description provided for @import.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get import;

  /// No description provided for @export.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get export;

  /// No description provided for @restore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restore;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @apply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get apply;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @forget.
  ///
  /// In en, this message translates to:
  /// **'Forget'**
  String get forget;

  /// No description provided for @go.
  ///
  /// In en, this message translates to:
  /// **'Go'**
  String get go;

  /// No description provided for @upload.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get upload;

  /// No description provided for @discard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discard;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @terminal.
  ///
  /// In en, this message translates to:
  /// **'Terminal'**
  String get terminal;

  /// No description provided for @connection.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get connection;

  /// No description provided for @authentication.
  ///
  /// In en, this message translates to:
  /// **'Authentication'**
  String get authentication;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @passphrase.
  ///
  /// In en, this message translates to:
  /// **'Passphrase'**
  String get passphrase;

  /// No description provided for @name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get name;

  /// No description provided for @host.
  ///
  /// In en, this message translates to:
  /// **'Host'**
  String get host;

  /// No description provided for @port.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get port;

  /// No description provided for @username.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get username;

  /// No description provided for @dark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get dark;

  /// No description provided for @light.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get light;

  /// No description provided for @system.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get system;

  /// No description provided for @all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// No description provided for @none.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get none;

  /// No description provided for @remember.
  ///
  /// In en, this message translates to:
  /// **'Remember'**
  String get remember;

  /// No description provided for @sshKeys.
  ///
  /// In en, this message translates to:
  /// **'SSH keys'**
  String get sshKeys;

  /// No description provided for @quickConnect.
  ///
  /// In en, this message translates to:
  /// **'Quick connect'**
  String get quickConnect;

  /// No description provided for @localTerminal.
  ///
  /// In en, this message translates to:
  /// **'Local Terminal'**
  String get localTerminal;

  /// No description provided for @linuxEnv.
  ///
  /// In en, this message translates to:
  /// **'Linux env'**
  String get linuxEnv;

  /// No description provided for @invalidAddress.
  ///
  /// In en, this message translates to:
  /// **'Invalid address. Use user@host:port'**
  String get invalidAddress;

  /// No description provided for @quickConnectFailed.
  ///
  /// In en, this message translates to:
  /// **'Quick connect failed: {error}'**
  String quickConnectFailed(String error);

  /// No description provided for @noHostsMatch.
  ///
  /// In en, this message translates to:
  /// **'No hosts match \"{query}\"'**
  String noHostsMatch(String query);

  /// No description provided for @viaHost.
  ///
  /// In en, this message translates to:
  /// **'via {name}'**
  String viaHost(String name);

  /// No description provided for @forwardCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 fwd} other{{count} fwd}}'**
  String forwardCount(int count);

  /// No description provided for @deleteHostTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete host'**
  String get deleteHostTitle;

  /// No description provided for @deleteHostConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"?'**
  String deleteHostConfirm(String name);

  /// No description provided for @hostCopyName.
  ///
  /// In en, this message translates to:
  /// **'{name} (copy)'**
  String hostCopyName(String name);

  /// No description provided for @newTab.
  ///
  /// In en, this message translates to:
  /// **'New tab'**
  String get newTab;

  /// No description provided for @hosts.
  ///
  /// In en, this message translates to:
  /// **'Hosts'**
  String get hosts;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @terminalColorScheme.
  ///
  /// In en, this message translates to:
  /// **'Terminal color scheme'**
  String get terminalColorScheme;

  /// No description provided for @schemesAvailable.
  ///
  /// In en, this message translates to:
  /// **'{count} available'**
  String schemesAvailable(int count);

  /// No description provided for @fontSize.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get fontSize;

  /// No description provided for @font.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get font;

  /// No description provided for @systemMonospace.
  ///
  /// In en, this message translates to:
  /// **'System monospace'**
  String get systemMonospace;

  /// No description provided for @cursor.
  ///
  /// In en, this message translates to:
  /// **'Cursor'**
  String get cursor;

  /// No description provided for @cursorBlock.
  ///
  /// In en, this message translates to:
  /// **'Block'**
  String get cursorBlock;

  /// No description provided for @cursorUnderline.
  ///
  /// In en, this message translates to:
  /// **'Underline'**
  String get cursorUnderline;

  /// No description provided for @cursorBar.
  ///
  /// In en, this message translates to:
  /// **'Bar'**
  String get cursorBar;

  /// No description provided for @linuxEnvSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Embedded Ubuntu · install / open / remove'**
  String get linuxEnvSubtitle;

  /// No description provided for @extraKeysBar.
  ///
  /// In en, this message translates to:
  /// **'Extra keys bar'**
  String get extraKeysBar;

  /// No description provided for @extraKeysBarSubtitle.
  ///
  /// In en, this message translates to:
  /// **'ESC, TAB, CTRL, ALT, arrows, F-keys'**
  String get extraKeysBarSubtitle;

  /// No description provided for @keepScreenOn.
  ///
  /// In en, this message translates to:
  /// **'Keep screen on in terminal'**
  String get keepScreenOn;

  /// No description provided for @vibrateOnBell.
  ///
  /// In en, this message translates to:
  /// **'Vibrate on bell'**
  String get vibrateOnBell;

  /// No description provided for @warnOnMultilinePaste.
  ///
  /// In en, this message translates to:
  /// **'Warn on multi-line paste'**
  String get warnOnMultilinePaste;

  /// No description provided for @confirmCloseTabs.
  ///
  /// In en, this message translates to:
  /// **'Confirm before closing connected tabs'**
  String get confirmCloseTabs;

  /// No description provided for @scrollbackLines.
  ///
  /// In en, this message translates to:
  /// **'Scrollback lines'**
  String get scrollbackLines;

  /// No description provided for @stayConnectedInBackground.
  ///
  /// In en, this message translates to:
  /// **'Stay connected in background'**
  String get stayConnectedInBackground;

  /// No description provided for @stayConnectedInBackgroundSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Shows a notification while sessions are open so Android keeps them alive'**
  String get stayConnectedInBackgroundSubtitle;

  /// No description provided for @backgroundBatterySettings.
  ///
  /// In en, this message translates to:
  /// **'Allow unrestricted background activity'**
  String get backgroundBatterySettings;

  /// No description provided for @backgroundBatterySettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Useful on Xiaomi and other phones that stop apps after a few seconds. Enable Autostart for Nabby too if your phone offers it.'**
  String get backgroundBatterySettingsSubtitle;

  /// No description provided for @knownHosts.
  ///
  /// In en, this message translates to:
  /// **'Known hosts'**
  String get knownHosts;

  /// No description provided for @savedHostKeys.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No saved host keys} =1{1 saved host key} other{{count} saved host keys}}'**
  String savedHostKeys(int count);

  /// No description provided for @data.
  ///
  /// In en, this message translates to:
  /// **'Data'**
  String get data;

  /// No description provided for @importFromTabby.
  ///
  /// In en, this message translates to:
  /// **'Import from Tabby'**
  String get importFromTabby;

  /// No description provided for @importFromTabbySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Pick config.yaml from Tabby desktop (~/.config/tabby/config.yaml)'**
  String get importFromTabbySubtitle;

  /// No description provided for @importSshHosts.
  ///
  /// In en, this message translates to:
  /// **'Import SSH hosts'**
  String get importSshHosts;

  /// No description provided for @importSshHostsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tabby, Nabby, Termius, PuTTY, SecureCRT, MobaXterm, OpenSSH, JSON/CSV, or address lists'**
  String get importSshHostsSubtitle;

  /// No description provided for @exportBackup.
  ///
  /// In en, this message translates to:
  /// **'Export backup'**
  String get exportBackup;

  /// No description provided for @exportBackupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Hosts, known hosts and settings; private keys optional (encrypted)'**
  String get exportBackupSubtitle;

  /// No description provided for @restoreBackup.
  ///
  /// In en, this message translates to:
  /// **'Restore backup'**
  String get restoreBackup;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @aboutDescription.
  ///
  /// In en, this message translates to:
  /// **'SSH & SFTP client for Android, inspired by Tabby (tabby.sh).'**
  String get aboutDescription;

  /// No description provided for @checkForUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get checkForUpdates;

  /// No description provided for @openSourceLicenses.
  ///
  /// In en, this message translates to:
  /// **'Open source licenses'**
  String get openSourceLicenses;

  /// No description provided for @noSshProfilesFound.
  ///
  /// In en, this message translates to:
  /// **'No SSH profiles found in that file'**
  String get noSshProfilesFound;

  /// No description provided for @importedProfiles.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Imported 1 SSH profile.} other{Imported {count} SSH profiles.}}'**
  String importedProfiles(int count);

  /// No description provided for @passwordsAndKeysAgain.
  ///
  /// In en, this message translates to:
  /// **'Passwords and keys must be added again.'**
  String get passwordsAndKeysAgain;

  /// No description provided for @externalImportSecrets.
  ///
  /// In en, this message translates to:
  /// **'Passwords and private keys are never copied from external imports.'**
  String get externalImportSecrets;

  /// No description provided for @importSourceWarnings.
  ///
  /// In en, this message translates to:
  /// **'Some source settings need review.'**
  String get importSourceWarnings;

  /// No description provided for @chooseImportConflicts.
  ///
  /// In en, this message translates to:
  /// **'Choose which existing hosts to update. Hosts you leave unchecked stay unchanged.'**
  String get chooseImportConflicts;

  /// No description provided for @importFailed.
  ///
  /// In en, this message translates to:
  /// **'Import failed: {error}'**
  String importFailed(String error);

  /// No description provided for @backupSavedWithKeys.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Backup saved with 1 encrypted key} other{Backup saved with {count} encrypted keys}}'**
  String backupSavedWithKeys(int count);

  /// No description provided for @backupSaved.
  ///
  /// In en, this message translates to:
  /// **'Backup saved (without passwords and keys)'**
  String get backupSaved;

  /// No description provided for @exportFailed.
  ///
  /// In en, this message translates to:
  /// **'Export failed: {error}'**
  String exportFailed(String error);

  /// No description provided for @exportBackupTitle.
  ///
  /// In en, this message translates to:
  /// **'Export backup'**
  String get exportBackupTitle;

  /// No description provided for @exportBackupHelp.
  ///
  /// In en, this message translates to:
  /// **'Anyone with this file can read host details, startup commands, fingerprints and settings. Saved login passwords are excluded.'**
  String get exportBackupHelp;

  /// No description provided for @includePrivateKeys.
  ///
  /// In en, this message translates to:
  /// **'Include private keys'**
  String get includePrivateKeys;

  /// No description provided for @includePrivateKeysSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your backup passphrase encrypts only the keys and their saved passphrases.'**
  String get includePrivateKeysSubtitle;

  /// No description provided for @backupPassphraseMin.
  ///
  /// In en, this message translates to:
  /// **'Backup passphrase (min 8 characters)'**
  String get backupPassphraseMin;

  /// No description provided for @repeatPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Repeat passphrase'**
  String get repeatPassphrase;

  /// No description provided for @passphraseWarning.
  ///
  /// In en, this message translates to:
  /// **'Anyone with this passphrase can use your keys. It cannot be recovered.'**
  String get passphraseWarning;

  /// No description provided for @backupPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Backup passphrase'**
  String get backupPassphrase;

  /// No description provided for @wrongPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Wrong passphrase or corrupt key backup'**
  String get wrongPassphrase;

  /// No description provided for @hostKeyConflictsTitle.
  ///
  /// In en, this message translates to:
  /// **'Host key conflicts'**
  String get hostKeyConflictsTitle;

  /// No description provided for @hostKeyConflictsMessage.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 host key in the backup differs from the saved one. Replace it?} other{{count} host keys in the backup differ from the saved ones. Replace them?}}'**
  String hostKeyConflictsMessage(int count);

  /// No description provided for @keysRestored.
  ///
  /// In en, this message translates to:
  /// **'{count} keys restored'**
  String keysRestored(int count);

  /// No description provided for @keysAlreadyPresent.
  ///
  /// In en, this message translates to:
  /// **'{count} keys already present'**
  String keysAlreadyPresent(int count);

  /// No description provided for @addedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} added'**
  String addedCount(int count);

  /// No description provided for @updatedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} updated'**
  String updatedCount(int count);

  /// No description provided for @skippedDuplicateCount.
  ///
  /// In en, this message translates to:
  /// **'{count} skipped (duplicate)'**
  String skippedDuplicateCount(int count);

  /// No description provided for @needKeyCount.
  ///
  /// In en, this message translates to:
  /// **'{count} need a key'**
  String needKeyCount(int count);

  /// No description provided for @hostKeysReplacedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} host keys replaced'**
  String hostKeysReplacedCount(int count);

  /// No description provided for @restoreDone.
  ///
  /// In en, this message translates to:
  /// **'Restore done: {summary}'**
  String restoreDone(String summary);

  /// No description provided for @nothingNew.
  ///
  /// In en, this message translates to:
  /// **'nothing new'**
  String get nothingNew;

  /// No description provided for @restoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Restore failed: {error}'**
  String restoreFailed(String error);

  /// No description provided for @noSavedHostKeys.
  ///
  /// In en, this message translates to:
  /// **'No saved host keys'**
  String get noSavedHostKeys;

  /// No description provided for @forgetHostKeyTitle.
  ///
  /// In en, this message translates to:
  /// **'Forget host key'**
  String get forgetHostKeyTitle;

  /// No description provided for @forgetAllHostKeysConfirm.
  ///
  /// In en, this message translates to:
  /// **'Forget all saved keys for {host}? You will be asked to verify it next time.'**
  String forgetAllHostKeysConfirm(String host);

  /// No description provided for @forgetHostKeyConfirm.
  ///
  /// In en, this message translates to:
  /// **'Forget the {type} key for {host}?'**
  String forgetHostKeyConfirm(String type, String host);

  /// No description provided for @forgetKey.
  ///
  /// In en, this message translates to:
  /// **'Forget {type}'**
  String forgetKey(String type);

  /// No description provided for @forgetAll.
  ///
  /// In en, this message translates to:
  /// **'Forget all'**
  String get forgetAll;

  /// No description provided for @editHost.
  ///
  /// In en, this message translates to:
  /// **'Edit host'**
  String get editHost;

  /// No description provided for @nameOptional.
  ///
  /// In en, this message translates to:
  /// **'Name (optional)'**
  String get nameOptional;

  /// No description provided for @required.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get required;

  /// No description provided for @groupOptional.
  ///
  /// In en, this message translates to:
  /// **'Group (optional)'**
  String get groupOptional;

  /// No description provided for @authAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get authAuto;

  /// No description provided for @authPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authPassword;

  /// No description provided for @authKey.
  ///
  /// In en, this message translates to:
  /// **'Key'**
  String get authKey;

  /// No description provided for @authInteractive.
  ///
  /// In en, this message translates to:
  /// **'Interactive'**
  String get authInteractive;

  /// No description provided for @savedPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Saved securely. Leave empty to keep, type to replace.'**
  String get savedPasswordHint;

  /// No description provided for @passwordHint.
  ///
  /// In en, this message translates to:
  /// **'Optional. Stored in Android Keystore. Asked on connect if empty.'**
  String get passwordHint;

  /// No description provided for @forgetSavedPassword.
  ///
  /// In en, this message translates to:
  /// **'Forget saved password'**
  String get forgetSavedPassword;

  /// No description provided for @showPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get showPassword;

  /// No description provided for @hidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get hidePassword;

  /// No description provided for @privateKey.
  ///
  /// In en, this message translates to:
  /// **'Private key'**
  String get privateKey;

  /// No description provided for @selectKeyForKeyAuth.
  ///
  /// In en, this message translates to:
  /// **'Select a key for key auth'**
  String get selectKeyForKeyAuth;

  /// No description provided for @manageKeys.
  ///
  /// In en, this message translates to:
  /// **'Manage keys'**
  String get manageKeys;

  /// No description provided for @jumpHostForwarding.
  ///
  /// In en, this message translates to:
  /// **'Jump host & forwarding'**
  String get jumpHostForwarding;

  /// No description provided for @jumpHost.
  ///
  /// In en, this message translates to:
  /// **'Jump host (ProxyJump)'**
  String get jumpHost;

  /// No description provided for @noneDirect.
  ///
  /// In en, this message translates to:
  /// **'None (direct)'**
  String get noneDirect;

  /// No description provided for @startupCommands.
  ///
  /// In en, this message translates to:
  /// **'Startup commands'**
  String get startupCommands;

  /// No description provided for @startupCommandsHelp.
  ///
  /// In en, this message translates to:
  /// **'Sent after login, one per line'**
  String get startupCommandsHelp;

  /// No description provided for @colorScheme.
  ///
  /// In en, this message translates to:
  /// **'Color scheme'**
  String get colorScheme;

  /// No description provided for @useGlobalDefault.
  ///
  /// In en, this message translates to:
  /// **'Use global default'**
  String get useGlobalDefault;

  /// No description provided for @accentColor.
  ///
  /// In en, this message translates to:
  /// **'Accent color'**
  String get accentColor;

  /// No description provided for @tagColor.
  ///
  /// In en, this message translates to:
  /// **'Tag color'**
  String get tagColor;

  /// No description provided for @advanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get advanced;

  /// No description provided for @keepalive.
  ///
  /// In en, this message translates to:
  /// **'Keepalive (s, 0=off)'**
  String get keepalive;

  /// No description provided for @timeout.
  ///
  /// In en, this message translates to:
  /// **'Timeout (s)'**
  String get timeout;

  /// No description provided for @portForward.
  ///
  /// In en, this message translates to:
  /// **'Port forward'**
  String get portForward;

  /// No description provided for @forwardLocal.
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get forwardLocal;

  /// No description provided for @forwardRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote'**
  String get forwardRemote;

  /// No description provided for @forwardSocks.
  ///
  /// In en, this message translates to:
  /// **'SOCKS'**
  String get forwardSocks;

  /// No description provided for @forwardLocalHelp.
  ///
  /// In en, this message translates to:
  /// **'Listen on this phone, connect from the server.'**
  String get forwardLocalHelp;

  /// No description provided for @forwardRemoteHelp.
  ///
  /// In en, this message translates to:
  /// **'Listen on the server, connect from this phone.'**
  String get forwardRemoteHelp;

  /// No description provided for @forwardDynamicHelp.
  ///
  /// In en, this message translates to:
  /// **'SOCKS5 proxy on this phone through the server.'**
  String get forwardDynamicHelp;

  /// No description provided for @bindAddress.
  ///
  /// In en, this message translates to:
  /// **'Bind address'**
  String get bindAddress;

  /// No description provided for @targetHost.
  ///
  /// In en, this message translates to:
  /// **'Target host'**
  String get targetHost;

  /// No description provided for @description.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get description;

  /// No description provided for @removePortForward.
  ///
  /// In en, this message translates to:
  /// **'Remove port forward'**
  String get removePortForward;

  /// No description provided for @generateKey.
  ///
  /// In en, this message translates to:
  /// **'Generate new Ed25519 key'**
  String get generateKey;

  /// No description provided for @importFromFile.
  ///
  /// In en, this message translates to:
  /// **'Import from file'**
  String get importFromFile;

  /// No description provided for @pastePrivateKey.
  ///
  /// In en, this message translates to:
  /// **'Paste private key'**
  String get pastePrivateKey;

  /// No description provided for @keyName.
  ///
  /// In en, this message translates to:
  /// **'Key name'**
  String get keyName;

  /// No description provided for @passphraseOptional.
  ///
  /// In en, this message translates to:
  /// **'Passphrase (optional)'**
  String get passphraseOptional;

  /// No description provided for @passphraseHelp.
  ///
  /// In en, this message translates to:
  /// **'Leave empty for no passphrase. It is not stored - you will be asked for it when connecting.'**
  String get passphraseHelp;

  /// No description provided for @keyGeneratedHelp.
  ///
  /// In en, this message translates to:
  /// **'Key generated. Copy the public key to ~/.ssh/authorized_keys on your server.'**
  String get keyGeneratedHelp;

  /// No description provided for @couldNotGenerateKey.
  ///
  /// In en, this message translates to:
  /// **'Could not generate key: {error}'**
  String couldNotGenerateKey(String error);

  /// No description provided for @keyPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Key passphrase'**
  String get keyPassphrase;

  /// No description provided for @keyEncryptedHelp.
  ///
  /// In en, this message translates to:
  /// **'This key is encrypted. Tick Remember to store the passphrase securely.'**
  String get keyEncryptedHelp;

  /// No description provided for @keyAlreadyImported.
  ///
  /// In en, this message translates to:
  /// **'Key already imported as \"{name}\"'**
  String keyAlreadyImported(String name);

  /// No description provided for @keyImported.
  ///
  /// In en, this message translates to:
  /// **'Key \"{name}\" imported'**
  String keyImported(String name);

  /// No description provided for @couldNotImportKey.
  ///
  /// In en, this message translates to:
  /// **'Could not import key: wrong passphrase or unsupported format'**
  String get couldNotImportKey;

  /// No description provided for @couldNotImportKeyError.
  ///
  /// In en, this message translates to:
  /// **'Could not import key: {error}'**
  String couldNotImportKeyError(String error);

  /// No description provided for @addKey.
  ///
  /// In en, this message translates to:
  /// **'Add key'**
  String get addKey;

  /// No description provided for @noKeysHelp.
  ///
  /// In en, this message translates to:
  /// **'No keys yet.\nGenerate a new key or import an existing one.\nPrivate keys are kept in the Android Keystore.'**
  String get noKeysHelp;

  /// No description provided for @usedByHosts.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{used by no hosts} =1{used by 1 host} other{used by {count} hosts}}'**
  String usedByHosts(int count);

  /// No description provided for @publicKeyCopied.
  ///
  /// In en, this message translates to:
  /// **'Public key copied'**
  String get publicKeyCopied;

  /// No description provided for @renameKey.
  ///
  /// In en, this message translates to:
  /// **'Rename key'**
  String get renameKey;

  /// No description provided for @deleteKeyTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete key'**
  String get deleteKeyTitle;

  /// No description provided for @deleteKeyConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"? Hosts using it will lose key auth.'**
  String deleteKeyConfirm(String name);

  /// No description provided for @copyPublicKey.
  ///
  /// In en, this message translates to:
  /// **'Copy public key'**
  String get copyPublicKey;

  /// No description provided for @sharePublicKey.
  ///
  /// In en, this message translates to:
  /// **'Share public key'**
  String get sharePublicKey;

  /// No description provided for @removeUbuntu.
  ///
  /// In en, this message translates to:
  /// **'Remove Ubuntu'**
  String get removeUbuntu;

  /// No description provided for @removeUbuntuTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove Ubuntu?'**
  String get removeUbuntuTitle;

  /// No description provided for @removeUbuntuMessage.
  ///
  /// In en, this message translates to:
  /// **'This deletes the embedded Ubuntu rootfs from \$HOME/linux. SSH hosts and keys are not touched.'**
  String get removeUbuntuMessage;

  /// No description provided for @removeFailed.
  ///
  /// In en, this message translates to:
  /// **'Remove failed: {error}'**
  String removeFailed(String error);

  /// No description provided for @ubuntuEmbedded.
  ///
  /// In en, this message translates to:
  /// **'Ubuntu · embedded'**
  String get ubuntuEmbedded;

  /// No description provided for @linuxEnvDescription.
  ///
  /// In en, this message translates to:
  /// **'Run Ubuntu inside Nabby with a private proot environment (same idea as Termux `proot-distro login ubuntu`). Files live under \$HOME/linux. SSH sessions stay separate.'**
  String get linuxEnvDescription;

  /// No description provided for @openLinuxEnv.
  ///
  /// In en, this message translates to:
  /// **'Open Linux env'**
  String get openLinuxEnv;

  /// No description provided for @installing.
  ///
  /// In en, this message translates to:
  /// **'Installing…'**
  String get installing;

  /// No description provided for @installUbuntu.
  ///
  /// In en, this message translates to:
  /// **'Install Ubuntu library'**
  String get installUbuntu;

  /// No description provided for @linuxEnvInstallHelp.
  ///
  /// In en, this message translates to:
  /// **'proot is bundled with the app. First install only downloads the Ubuntu rootfs into \$HOME/linux (~200–400 MB). Cached downloads resume and keep their checkmarks. SSH is untouched.'**
  String get linuxEnvInstallHelp;

  /// No description provided for @tips.
  ///
  /// In en, this message translates to:
  /// **'Tips'**
  String get tips;

  /// No description provided for @tipLocalTerminal.
  ///
  /// In en, this message translates to:
  /// **'Use Local Terminal for a quick Android shell without Ubuntu.'**
  String get tipLocalTerminal;

  /// No description provided for @tipLinuxEnvPersists.
  ///
  /// In en, this message translates to:
  /// **'Linux env keeps packages and files after you close the tab.'**
  String get tipLinuxEnvPersists;

  /// No description provided for @tipAptPackages.
  ///
  /// In en, this message translates to:
  /// **'Need apt packages? Open Linux env, then run apt update && apt install …'**
  String get tipAptPackages;

  /// No description provided for @requirements.
  ///
  /// In en, this message translates to:
  /// **'Requirements'**
  String get requirements;

  /// No description provided for @ubuntuReady.
  ///
  /// In en, this message translates to:
  /// **'Ubuntu ready'**
  String get ubuntuReady;

  /// No description provided for @setupFailed.
  ///
  /// In en, this message translates to:
  /// **'Setup failed'**
  String get setupFailed;

  /// No description provided for @checking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get checking;

  /// No description provided for @notInstalled.
  ///
  /// In en, this message translates to:
  /// **'Not installed'**
  String get notInstalled;

  /// No description provided for @linuxEnvReadySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Stored in \$HOME/linux · tap Open for proot-distro login ubuntu'**
  String get linuxEnvReadySubtitle;

  /// No description provided for @linuxEnvInstallSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Install once (resumable). SSH is never modified.'**
  String get linuxEnvInstallSubtitle;

  /// No description provided for @colorSchemesTitle.
  ///
  /// In en, this message translates to:
  /// **'Color schemes ({count})'**
  String colorSchemesTitle(int count);

  /// No description provided for @searchSchemes.
  ///
  /// In en, this message translates to:
  /// **'Search schemes'**
  String get searchSchemes;

  /// No description provided for @followAppScheme.
  ///
  /// In en, this message translates to:
  /// **'Follow the app-wide terminal scheme'**
  String get followAppScheme;

  /// No description provided for @pasteMultipleLinesTitle.
  ///
  /// In en, this message translates to:
  /// **'Paste multiple lines?'**
  String get pasteMultipleLinesTitle;

  /// No description provided for @pasteMultipleLinesMessage.
  ///
  /// In en, this message translates to:
  /// **'You are about to paste {count} lines. They may run as commands.'**
  String pasteMultipleLinesMessage(int count);

  /// No description provided for @nothingSelected.
  ///
  /// In en, this message translates to:
  /// **'Nothing selected. Long-press to select text.'**
  String get nothingSelected;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copied;

  /// No description provided for @disconnectFrom.
  ///
  /// In en, this message translates to:
  /// **'Disconnect from {name}?'**
  String disconnectFrom(String name);

  /// No description provided for @openNewTab.
  ///
  /// In en, this message translates to:
  /// **'Open new tab'**
  String get openNewTab;

  /// No description provided for @androidShellSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Android shell · Termux-style'**
  String get androidShellSubtitle;

  /// No description provided for @linuxEnvTabSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Ubuntu · proot-distro login'**
  String get linuxEnvTabSubtitle;

  /// No description provided for @duplicateTabNamed.
  ///
  /// In en, this message translates to:
  /// **'Duplicate \"{name}\"'**
  String duplicateTabNamed(String name);

  /// No description provided for @noOpenSessions.
  ///
  /// In en, this message translates to:
  /// **'No open sessions'**
  String get noOpenSessions;

  /// No description provided for @dragToSelect.
  ///
  /// In en, this message translates to:
  /// **'Drag to select'**
  String get dragToSelect;

  /// No description provided for @cannotListPath.
  ///
  /// In en, this message translates to:
  /// **'Connected, but cannot list {path}'**
  String cannotListPath(String path);

  /// No description provided for @connectionLost.
  ///
  /// In en, this message translates to:
  /// **'Connection lost'**
  String get connectionLost;

  /// No description provided for @connectionLostWithError.
  ///
  /// In en, this message translates to:
  /// **'Connection lost: {error}'**
  String connectionLostWithError(String error);

  /// No description provided for @cannotOpenPath.
  ///
  /// In en, this message translates to:
  /// **'Cannot open {path}: {error}'**
  String cannotOpenPath(String path, String error);

  /// No description provided for @savedTo.
  ///
  /// In en, this message translates to:
  /// **'Saved to {path}'**
  String savedTo(String path);

  /// No description provided for @incompleteTransfer.
  ///
  /// In en, this message translates to:
  /// **'The transfer stopped before all the data arrived.'**
  String get incompleteTransfer;

  /// No description provided for @savedFile.
  ///
  /// In en, this message translates to:
  /// **'Saved {name}'**
  String savedFile(String name);

  /// No description provided for @downloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Download failed: {error}'**
  String downloadFailed(String error);

  /// No description provided for @failedWithError.
  ///
  /// In en, this message translates to:
  /// **'Failed: {error}'**
  String failedWithError(String error);

  /// No description provided for @cannotEditUnknownSize.
  ///
  /// In en, this message translates to:
  /// **'Cannot edit: unknown file size'**
  String get cannotEditUnknownSize;

  /// No description provided for @fileTooLargeToEdit.
  ///
  /// In en, this message translates to:
  /// **'File too large to edit here (max 2 MB)'**
  String get fileTooLargeToEdit;

  /// No description provided for @cannotOpenFile.
  ///
  /// In en, this message translates to:
  /// **'Cannot open file: {error}'**
  String cannotOpenFile(String error);

  /// No description provided for @notTextFileBinary.
  ///
  /// In en, this message translates to:
  /// **'Not a text file (contains binary data)'**
  String get notTextFileBinary;

  /// No description provided for @notTextFileUtf8.
  ///
  /// In en, this message translates to:
  /// **'Not a text file (invalid UTF-8)'**
  String get notTextFileUtf8;

  /// No description provided for @overwriteTitle.
  ///
  /// In en, this message translates to:
  /// **'Overwrite'**
  String get overwriteTitle;

  /// No description provided for @fileExistsReplace.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" already exists. Replace it?'**
  String fileExistsReplace(String name);

  /// No description provided for @uploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Upload of {name} failed: {error}'**
  String uploadFailed(String name, String error);

  /// No description provided for @newFolder.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get newFolder;

  /// No description provided for @newFile.
  ///
  /// In en, this message translates to:
  /// **'New file'**
  String get newFile;

  /// No description provided for @permissionsOctal.
  ///
  /// In en, this message translates to:
  /// **'Permissions (octal)'**
  String get permissionsOctal;

  /// No description provided for @invalidMode.
  ///
  /// In en, this message translates to:
  /// **'Invalid mode'**
  String get invalidMode;

  /// No description provided for @folderTooDeep.
  ///
  /// In en, this message translates to:
  /// **'Folder nested too deep: {path}'**
  String folderTooDeep(String path);

  /// No description provided for @cannotListWithError.
  ///
  /// In en, this message translates to:
  /// **'Cannot list {path}: {error}'**
  String cannotListWithError(String path, String error);

  /// No description provided for @cannotDeleteWithError.
  ///
  /// In en, this message translates to:
  /// **'Cannot delete {path}: {error}'**
  String cannotDeleteWithError(String path, String error);

  /// No description provided for @kindLink.
  ///
  /// In en, this message translates to:
  /// **'link'**
  String get kindLink;

  /// No description provided for @kindFolder.
  ///
  /// In en, this message translates to:
  /// **'folder'**
  String get kindFolder;

  /// No description provided for @kindFile.
  ///
  /// In en, this message translates to:
  /// **'file'**
  String get kindFile;

  /// No description provided for @deleteFolderConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete folder \"{name}\" and everything inside it?'**
  String deleteFolderConfirm(String name);

  /// No description provided for @deleteFileConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete {kind} \"{name}\"?'**
  String deleteFileConfirm(String kind, String name);

  /// No description provided for @someItemsNotDeleted.
  ///
  /// In en, this message translates to:
  /// **'Some items could not be deleted'**
  String get someItemsNotDeleted;

  /// No description provided for @downloadToNabby.
  ///
  /// In en, this message translates to:
  /// **'Download to Download/Nabby'**
  String get downloadToNabby;

  /// No description provided for @openWithShare.
  ///
  /// In en, this message translates to:
  /// **'Open with / share'**
  String get openWithShare;

  /// No description provided for @renameMove.
  ///
  /// In en, this message translates to:
  /// **'Rename / move'**
  String get renameMove;

  /// No description provided for @permissions.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get permissions;

  /// No description provided for @copyPath.
  ///
  /// In en, this message translates to:
  /// **'Copy path'**
  String get copyPath;

  /// No description provided for @pathCopied.
  ///
  /// In en, this message translates to:
  /// **'Path copied'**
  String get pathCopied;

  /// No description provided for @upOneFolder.
  ///
  /// In en, this message translates to:
  /// **'Up one folder'**
  String get upOneFolder;

  /// No description provided for @closeSftp.
  ///
  /// In en, this message translates to:
  /// **'Close SFTP'**
  String get closeSftp;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// No description provided for @goToPath.
  ///
  /// In en, this message translates to:
  /// **'Go to path'**
  String get goToPath;

  /// No description provided for @emptyFolder.
  ///
  /// In en, this message translates to:
  /// **'This folder is empty'**
  String get emptyFolder;

  /// No description provided for @showHiddenFiles.
  ///
  /// In en, this message translates to:
  /// **'Show hidden files'**
  String get showHiddenFiles;

  /// No description provided for @sortByName.
  ///
  /// In en, this message translates to:
  /// **'Sort by name'**
  String get sortByName;

  /// No description provided for @sortBySize.
  ///
  /// In en, this message translates to:
  /// **'Sort by size'**
  String get sortBySize;

  /// No description provided for @sortByDate.
  ///
  /// In en, this message translates to:
  /// **'Sort by date'**
  String get sortByDate;

  /// No description provided for @copyCurrentPath.
  ///
  /// In en, this message translates to:
  /// **'Copy current path'**
  String get copyCurrentPath;

  /// No description provided for @discardChangesTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get discardChangesTitle;

  /// No description provided for @discardChangesMessage.
  ///
  /// In en, this message translates to:
  /// **'You have unsaved changes.'**
  String get discardChangesMessage;

  /// No description provided for @saved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get saved;

  /// No description provided for @saveFailed.
  ///
  /// In en, this message translates to:
  /// **'Save failed: {error}'**
  String saveFailed(String error);

  /// No description provided for @hostKeyChangedTitle.
  ///
  /// In en, this message translates to:
  /// **'Host key has changed!'**
  String get hostKeyChangedTitle;

  /// No description provided for @unknownHostKeyTitle.
  ///
  /// In en, this message translates to:
  /// **'Unknown host key'**
  String get unknownHostKeyTitle;

  /// No description provided for @hostKeyChangedWarning.
  ///
  /// In en, this message translates to:
  /// **'The host key for this server differs from the one saved before. Someone could be intercepting your connection (man-in-the-middle), or the server was reinstalled. Only continue if you know why it changed.'**
  String get hostKeyChangedWarning;

  /// No description provided for @hostLabel.
  ///
  /// In en, this message translates to:
  /// **'Host: {host}'**
  String hostLabel(String host);

  /// No description provided for @keyTypeLabel.
  ///
  /// In en, this message translates to:
  /// **'Key type: {type}'**
  String keyTypeLabel(String type);

  /// No description provided for @fingerprintLabel.
  ///
  /// In en, this message translates to:
  /// **'Fingerprint:'**
  String get fingerprintLabel;

  /// No description provided for @previouslySavedLabel.
  ///
  /// In en, this message translates to:
  /// **'Previously saved:'**
  String get previouslySavedLabel;

  /// No description provided for @acceptOnce.
  ///
  /// In en, this message translates to:
  /// **'Accept once'**
  String get acceptOnce;

  /// No description provided for @acceptAndSave.
  ///
  /// In en, this message translates to:
  /// **'Accept & save'**
  String get acceptAndSave;

  /// No description provided for @reject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get reject;

  /// No description provided for @passwordMustNotBeEmpty.
  ///
  /// In en, this message translates to:
  /// **'Password must not be empty'**
  String get passwordMustNotBeEmpty;

  /// No description provided for @passwordsDoNotMatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get passwordsDoNotMatch;

  /// No description provided for @changePasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get changePasswordTitle;

  /// No description provided for @currentPassword.
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get currentPassword;

  /// No description provided for @newPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get newPassword;

  /// No description provided for @confirmNewPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm new password'**
  String get confirmNewPassword;

  /// No description provided for @change.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get change;

  /// No description provided for @confirmItIsYou.
  ///
  /// In en, this message translates to:
  /// **'Confirm it is you'**
  String get confirmItIsYou;

  /// No description provided for @chooseHost.
  ///
  /// In en, this message translates to:
  /// **'Choose a host from the results.'**
  String get chooseHost;

  /// No description provided for @saveAndConnect.
  ///
  /// In en, this message translates to:
  /// **'Save & connect'**
  String get saveAndConnect;

  /// No description provided for @saveHost.
  ///
  /// In en, this message translates to:
  /// **'Save host'**
  String get saveHost;

  /// No description provided for @invalidHost.
  ///
  /// In en, this message translates to:
  /// **'Enter a hostname or IP address.'**
  String get invalidHost;

  /// No description provided for @invalidUsername.
  ///
  /// In en, this message translates to:
  /// **'Check the username.'**
  String get invalidUsername;

  /// No description provided for @applyAddress.
  ///
  /// In en, this message translates to:
  /// **'Use {address}'**
  String applyAddress(String address);

  /// No description provided for @passwordWillReset.
  ///
  /// In en, this message translates to:
  /// **'Changing the server or username removes the saved password.'**
  String get passwordWillReset;

  /// No description provided for @passwordRemoved.
  ///
  /// In en, this message translates to:
  /// **'The saved password will be removed when you save.'**
  String get passwordRemoved;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @resumeSession.
  ///
  /// In en, this message translates to:
  /// **'Resume session'**
  String get resumeSession;

  /// No description provided for @sessions.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get sessions;

  /// No description provided for @connected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get connected;

  /// No description provided for @connecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get connecting;

  /// No description provided for @disconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get disconnected;

  /// No description provided for @connectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Connection failed'**
  String get connectionFailed;

  /// No description provided for @disconnectAll.
  ///
  /// In en, this message translates to:
  /// **'Disconnect all'**
  String get disconnectAll;

  /// No description provided for @disconnectAllConfirm.
  ///
  /// In en, this message translates to:
  /// **'Close every tab, including local shells and file transfers?'**
  String get disconnectAllConfirm;

  /// No description provided for @newConnection.
  ///
  /// In en, this message translates to:
  /// **'Open new terminal'**
  String get newConnection;

  /// No description provided for @copyAddress.
  ///
  /// In en, this message translates to:
  /// **'Copy address'**
  String get copyAddress;

  /// No description provided for @hostActions.
  ///
  /// In en, this message translates to:
  /// **'Actions for {name}'**
  String hostActions(String name);

  /// No description provided for @recentUse.
  ///
  /// In en, this message translates to:
  /// **'Last used {date}'**
  String recentUse(String date);

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// No description provided for @onDevice.
  ///
  /// In en, this message translates to:
  /// **'On this device'**
  String get onDevice;

  /// No description provided for @searchHosts.
  ///
  /// In en, this message translates to:
  /// **'Search hosts'**
  String get searchHosts;

  /// No description provided for @searchFiles.
  ///
  /// In en, this message translates to:
  /// **'Search this folder'**
  String get searchFiles;

  /// No description provided for @noFileMatches.
  ///
  /// In en, this message translates to:
  /// **'No matching files or folders'**
  String get noFileMatches;

  /// No description provided for @findInTerminal.
  ///
  /// In en, this message translates to:
  /// **'Find in terminal'**
  String get findInTerminal;

  /// No description provided for @previousMatch.
  ///
  /// In en, this message translates to:
  /// **'Previous match'**
  String get previousMatch;

  /// No description provided for @nextMatch.
  ///
  /// In en, this message translates to:
  /// **'Next match'**
  String get nextMatch;

  /// No description provided for @noMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches'**
  String get noMatches;

  /// No description provided for @closeSearch.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get closeSearch;

  /// No description provided for @restart.
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get restart;

  /// No description provided for @clipboardEmpty.
  ///
  /// In en, this message translates to:
  /// **'The clipboard has no text.'**
  String get clipboardEmpty;

  /// No description provided for @sessionChanged.
  ///
  /// In en, this message translates to:
  /// **'The active session changed. Paste again in the intended tab.'**
  String get sessionChanged;

  /// No description provided for @passwordForHost.
  ///
  /// In en, this message translates to:
  /// **'Password for {address}'**
  String passwordForHost(String address);

  /// No description provided for @passphraseForKey.
  ///
  /// In en, this message translates to:
  /// **'Passphrase for “{name}”'**
  String passphraseForKey(String name);

  /// No description provided for @wrongKeyPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Incorrect passphrase. Try again.'**
  String get wrongKeyPassphrase;

  /// No description provided for @authenticationRetry.
  ///
  /// In en, this message translates to:
  /// **'Authentication failed. Try again.'**
  String get authenticationRetry;

  /// No description provided for @addressSaved.
  ///
  /// In en, this message translates to:
  /// **'Quick connect saves this address to Hosts.'**
  String get addressSaved;

  /// No description provided for @newSession.
  ///
  /// In en, this message translates to:
  /// **'New session'**
  String get newSession;

  /// No description provided for @openSession.
  ///
  /// In en, this message translates to:
  /// **'Open session'**
  String get openSession;

  /// No description provided for @terminalSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Find text'**
  String get terminalSearchHint;

  /// No description provided for @remoteChanged.
  ///
  /// In en, this message translates to:
  /// **'The file changed on the server. Reopen it before saving. Your draft is still here.'**
  String get remoteChanged;

  /// No description provided for @uploadConflict.
  ///
  /// In en, this message translates to:
  /// **'The destination changed. Refresh the folder and try again.'**
  String get uploadConflict;

  /// No description provided for @cannotReplaceType.
  ///
  /// In en, this message translates to:
  /// **'Choose a different filename. This path is a folder or link.'**
  String get cannotReplaceType;

  /// No description provided for @invalidFilename.
  ///
  /// In en, this message translates to:
  /// **'Invalid filename'**
  String get invalidFilename;

  /// No description provided for @transfers.
  ///
  /// In en, this message translates to:
  /// **'Transfers'**
  String get transfers;

  /// No description provided for @transferComplete.
  ///
  /// In en, this message translates to:
  /// **'Transfer complete'**
  String get transferComplete;

  /// No description provided for @transferInProgress.
  ///
  /// In en, this message translates to:
  /// **'A transfer is still running. Closing this tab will interrupt it.'**
  String get transferInProgress;

  /// No description provided for @transferBusy.
  ///
  /// In en, this message translates to:
  /// **'An upload is already running.'**
  String get transferBusy;

  /// No description provided for @folderActions.
  ///
  /// In en, this message translates to:
  /// **'Folder options'**
  String get folderActions;

  /// No description provided for @dismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get dismiss;

  /// No description provided for @fileOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open the selected file.'**
  String get fileOpenFailed;

  /// No description provided for @copyDraft.
  ///
  /// In en, this message translates to:
  /// **'Copy draft'**
  String get copyDraft;

  /// No description provided for @draftCopied.
  ///
  /// In en, this message translates to:
  /// **'Draft copied'**
  String get draftCopied;

  /// No description provided for @unsupportedBackup.
  ///
  /// In en, this message translates to:
  /// **'Choose a valid Nabby backup.'**
  String get unsupportedBackup;

  /// No description provided for @finalizeDownloadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save the download. Check the location and available space.'**
  String get finalizeDownloadError;

  /// No description provided for @fileSizeLimit.
  ///
  /// In en, this message translates to:
  /// **'Choose a file smaller than {count} MB.'**
  String fileSizeLimit(int count);

  /// No description provided for @newFolderHint.
  ///
  /// In en, this message translates to:
  /// **'Folder name'**
  String get newFolderHint;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @preferencesError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save this setting. Try again.'**
  String get preferencesError;

  /// No description provided for @reviewImport.
  ///
  /// In en, this message translates to:
  /// **'Review import'**
  String get reviewImport;

  /// No description provided for @reviewRestore.
  ///
  /// In en, this message translates to:
  /// **'Review backup'**
  String get reviewRestore;

  /// No description provided for @reviewHint.
  ///
  /// In en, this message translates to:
  /// **'Only use files from a source you trust.'**
  String get reviewHint;

  /// No description provided for @importNewHosts.
  ///
  /// In en, this message translates to:
  /// **'New hosts ({count})'**
  String importNewHosts(int count);

  /// No description provided for @importUpdates.
  ///
  /// In en, this message translates to:
  /// **'Update saved hosts ({count})'**
  String importUpdates(int count);

  /// No description provided for @importKeys.
  ///
  /// In en, this message translates to:
  /// **'New private keys ({count})'**
  String importKeys(int count);

  /// No description provided for @includeCommands.
  ///
  /// In en, this message translates to:
  /// **'Include startup commands and port forwards ({count})'**
  String includeCommands(int count);

  /// No description provided for @commandsWarning.
  ///
  /// In en, this message translates to:
  /// **'These run automatically when you connect.'**
  String get commandsWarning;

  /// No description provided for @importKnown.
  ///
  /// In en, this message translates to:
  /// **'Trust new server fingerprints ({count})'**
  String importKnown(int count);

  /// No description provided for @replaceKnown.
  ///
  /// In en, this message translates to:
  /// **'Replace changed fingerprints ({count})'**
  String replaceKnown(int count);

  /// No description provided for @fingerprintWarning.
  ///
  /// In en, this message translates to:
  /// **'Verify these fingerprints with the server owner first.'**
  String get fingerprintWarning;

  /// No description provided for @importPreferences.
  ///
  /// In en, this message translates to:
  /// **'Apply the saved settings'**
  String get importPreferences;

  /// No description provided for @preferencesRestored.
  ///
  /// In en, this message translates to:
  /// **'Settings restored'**
  String get preferencesRestored;

  /// No description provided for @importedFingerprints.
  ///
  /// In en, this message translates to:
  /// **'Server fingerprints saved ({count})'**
  String importedFingerprints(int count);

  /// No description provided for @importJumpMissing.
  ///
  /// In en, this message translates to:
  /// **'Missing jump hosts ({count}). These connections will be direct.'**
  String importJumpMissing(int count);

  /// No description provided for @importUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Can’t read this file. Check the format and try again.'**
  String get importUnavailable;

  /// No description provided for @importWriteFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t finish saving. Check the imported items before retrying.'**
  String get importWriteFailed;

  /// No description provided for @exportUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t create the backup. Check device storage and access to your keys.'**
  String get exportUnavailable;

  /// No description provided for @preparingBackup.
  ///
  /// In en, this message translates to:
  /// **'Preparing backup…'**
  String get preparingBackup;

  /// No description provided for @readingFile.
  ///
  /// In en, this message translates to:
  /// **'Reading file…'**
  String get readingFile;

  /// No description provided for @importingData.
  ///
  /// In en, this message translates to:
  /// **'Saving imported data…'**
  String get importingData;

  /// No description provided for @keyProcessing.
  ///
  /// In en, this message translates to:
  /// **'Processing key…'**
  String get keyProcessing;

  /// No description provided for @credentialNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t remember this credential on your device.'**
  String get credentialNotSaved;

  /// No description provided for @publicKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'Public key'**
  String get publicKeyLabel;

  /// No description provided for @keyCreationFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t generate or save the key. Check your device storage and try again.'**
  String get keyCreationFailed;

  /// No description provided for @keyActionFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t complete this key action. Try again.'**
  String get keyActionFailed;

  /// No description provided for @allowPasteKey.
  ///
  /// In en, this message translates to:
  /// **'Paste your OpenSSH or PEM private key.'**
  String get allowPasteKey;

  /// No description provided for @hostSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save this host. Check device storage and try again.'**
  String get hostSaveFailed;

  /// No description provided for @changeSearch.
  ///
  /// In en, this message translates to:
  /// **'Try another name or clear the filters.'**
  String get changeSearch;

  /// No description provided for @hostPasswordFailed.
  ///
  /// In en, this message translates to:
  /// **'Host saved. The password change couldn’t be saved.'**
  String get hostPasswordFailed;

  /// No description provided for @hostActionFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t update this host. Please try again.'**
  String get hostActionFailed;

  /// No description provided for @hostKeySaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save this fingerprint. Verify it again next time.'**
  String get hostKeySaveFailed;

  /// No description provided for @backupPassphraseMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passphrases don’t match.'**
  String get backupPassphraseMismatch;

  /// No description provided for @backupPassphraseShort.
  ///
  /// In en, this message translates to:
  /// **'Use at least 8 characters.'**
  String get backupPassphraseShort;

  /// No description provided for @updateBusy.
  ///
  /// In en, this message translates to:
  /// **'An update check or download is in progress.'**
  String get updateBusy;

  /// No description provided for @updatesViaPlay.
  ///
  /// In en, this message translates to:
  /// **'Updates are available through Google Play.'**
  String get updatesViaPlay;

  /// No description provided for @updateCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t check for updates. Try again later.'**
  String get updateCheckFailed;

  /// No description provided for @updateLatest.
  ///
  /// In en, this message translates to:
  /// **'You have the latest version.'**
  String get updateLatest;

  /// No description provided for @updateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get updateAvailable;

  /// No description provided for @updateReady.
  ///
  /// In en, this message translates to:
  /// **'Update ready'**
  String get updateReady;

  /// No description provided for @updateReview.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get updateReview;

  /// No description provided for @updateDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get updateDownload;

  /// No description provided for @updateInBackground.
  ///
  /// In en, this message translates to:
  /// **'Download the update in the background? You can keep using Nabby until you choose to restart.'**
  String get updateInBackground;

  /// No description provided for @updateRestart.
  ///
  /// In en, this message translates to:
  /// **'Restart Nabby to install the update?'**
  String get updateRestart;

  /// No description provided for @updateRestartWithTabs.
  ///
  /// In en, this message translates to:
  /// **'Restarting closes all tabs and stops file transfers. Save your work before installing the update.'**
  String get updateRestartWithTabs;

  /// No description provided for @updateFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t install the update. Try again from Google Play.'**
  String get updateFailed;

  /// No description provided for @updateOnPlay.
  ///
  /// In en, this message translates to:
  /// **'An update is available on Google Play.'**
  String get updateOnPlay;

  /// No description provided for @cancelTransfer.
  ///
  /// In en, this message translates to:
  /// **'Cancel transfer of {name}'**
  String cancelTransfer(String name);

  /// No description provided for @cancellingTransfer.
  ///
  /// In en, this message translates to:
  /// **'Cancelling…'**
  String get cancellingTransfer;

  /// No description provided for @transferCancelled.
  ///
  /// In en, this message translates to:
  /// **'Transfer cancelled'**
  String get transferCancelled;

  /// No description provided for @finishingTransfer.
  ///
  /// In en, this message translates to:
  /// **'Finishing…'**
  String get finishingTransfer;

  /// No description provided for @transferSpeed.
  ///
  /// In en, this message translates to:
  /// **'{size}/s'**
  String transferSpeed(String size);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
