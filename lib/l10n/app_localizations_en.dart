// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Nabby';

  @override
  String get cancel => 'Cancel';

  @override
  String get ok => 'OK';

  @override
  String get homeSearchHint => 'Search hosts or enter user@host';

  @override
  String get newHost => 'New host';

  @override
  String get noHosts => 'Save your first host';

  @override
  String get noHostsHelp =>
      'Add an SSH connection to open a terminal or browse files with SFTP.';

  @override
  String get androidShell => 'Android shell';

  @override
  String get ubuntuLabel => 'Ubuntu';

  @override
  String get noFavorites => 'Star a host to find it here.';

  @override
  String get noRecent => 'Hosts you connect to will appear here.';

  @override
  String get favorites => 'Favorites';

  @override
  String get recent => 'Recent';

  @override
  String get ungrouped => 'Ungrouped';

  @override
  String openTabs(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count open tabs',
      one: '1 open tab',
    );
    return '$_temp0';
  }

  @override
  String connectedCount(int count) {
    return '$count connected';
  }

  @override
  String get connect => 'Connect';

  @override
  String get openSftp => 'Open SFTP';

  @override
  String get edit => 'Edit';

  @override
  String get addFavorite => 'Add to favorites';

  @override
  String get removeFavorite => 'Remove favorite';

  @override
  String get duplicate => 'Duplicate';

  @override
  String get delete => 'Delete';

  @override
  String get lockedTitle => 'Nabby is locked';

  @override
  String get lockedSubtitle =>
      'Unlock with your fingerprint, face or device PIN.';

  @override
  String get unlock => 'Unlock';

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'System default';

  @override
  String get security => 'Security';

  @override
  String get appLock => 'App lock';

  @override
  String get appLockSubtitle =>
      'Unlock with biometrics or your device PIN. Blocks screenshots and hides recent app previews.';

  @override
  String get appLockUnsupported =>
      'Set up a screen lock on this device to use app lock';

  @override
  String get sftpFiles => 'SFTP files';

  @override
  String get paste => 'Paste';

  @override
  String get copySelection => 'Copy selection';

  @override
  String get selectText => 'Select text';

  @override
  String get selectAll => 'Select all';

  @override
  String get showKeyboard => 'Show keyboard';

  @override
  String get biggerFont => 'Bigger font';

  @override
  String get smallerFont => 'Smaller font';

  @override
  String get toggleExtraKeys => 'Toggle extra keys';

  @override
  String get addPortForward => 'Add port forward';

  @override
  String get clear => 'Clear';

  @override
  String get reconnect => 'Reconnect';

  @override
  String get duplicateTab => 'Duplicate tab';

  @override
  String get closeTab => 'Close tab';

  @override
  String get save => 'Save';

  @override
  String get close => 'Close';

  @override
  String get done => 'Done';

  @override
  String get retry => 'Retry';

  @override
  String get rename => 'Rename';

  @override
  String get replace => 'Replace';

  @override
  String get import => 'Import';

  @override
  String get export => 'Export';

  @override
  String get restore => 'Restore';

  @override
  String get create => 'Create';

  @override
  String get apply => 'Apply';

  @override
  String get remove => 'Remove';

  @override
  String get forget => 'Forget';

  @override
  String get go => 'Go';

  @override
  String get upload => 'Upload';

  @override
  String get discard => 'Discard';

  @override
  String get settings => 'Settings';

  @override
  String get terminal => 'Terminal';

  @override
  String get connection => 'Connection';

  @override
  String get authentication => 'Authentication';

  @override
  String get password => 'Password';

  @override
  String get passphrase => 'Passphrase';

  @override
  String get name => 'Name';

  @override
  String get host => 'Host';

  @override
  String get port => 'Port';

  @override
  String get username => 'Username';

  @override
  String get dark => 'Dark';

  @override
  String get light => 'Light';

  @override
  String get system => 'System';

  @override
  String get all => 'All';

  @override
  String get none => 'None';

  @override
  String get remember => 'Remember';

  @override
  String get sshKeys => 'SSH keys';

  @override
  String get quickConnect => 'Quick connect';

  @override
  String get localTerminal => 'Local Terminal';

  @override
  String get linuxEnv => 'Linux env';

  @override
  String get invalidAddress => 'Invalid address. Use user@host:port';

  @override
  String quickConnectFailed(String error) {
    return 'Quick connect failed: $error';
  }

  @override
  String noHostsMatch(String query) {
    return 'No hosts match \"$query\"';
  }

  @override
  String viaHost(String name) {
    return 'via $name';
  }

  @override
  String forwardCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fwd',
      one: '1 fwd',
    );
    return '$_temp0';
  }

  @override
  String get deleteHostTitle => 'Delete host';

  @override
  String deleteHostConfirm(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String hostCopyName(String name) {
    return '$name (copy)';
  }

  @override
  String get newTab => 'New tab';

  @override
  String get hosts => 'Hosts';

  @override
  String get appearance => 'Appearance';

  @override
  String get terminalColorScheme => 'Terminal color scheme';

  @override
  String schemesAvailable(int count) {
    return '$count available';
  }

  @override
  String get fontSize => 'Font size';

  @override
  String get font => 'Font';

  @override
  String get systemMonospace => 'System monospace';

  @override
  String get cursor => 'Cursor';

  @override
  String get cursorBlock => 'Block';

  @override
  String get cursorUnderline => 'Underline';

  @override
  String get cursorBar => 'Bar';

  @override
  String get linuxEnvSubtitle => 'Embedded Ubuntu · install / open / remove';

  @override
  String get extraKeysBar => 'Extra keys bar';

  @override
  String get extraKeysBarSubtitle => 'ESC, TAB, CTRL, ALT, arrows, F-keys';

  @override
  String get keepScreenOn => 'Keep screen on in terminal';

  @override
  String get vibrateOnBell => 'Vibrate on bell';

  @override
  String get warnOnMultilinePaste => 'Warn on multi-line paste';

  @override
  String get confirmCloseTabs => 'Confirm before closing connected tabs';

  @override
  String get scrollbackLines => 'Scrollback lines';

  @override
  String get stayConnectedInBackground => 'Stay connected in background';

  @override
  String get stayConnectedInBackgroundSubtitle =>
      'Shows a notification while sessions are open so Android keeps them alive';

  @override
  String get backgroundBatterySettings =>
      'Allow unrestricted background activity';

  @override
  String get backgroundBatterySettingsSubtitle =>
      'Useful on Xiaomi and other phones that stop apps after a few seconds. Enable Autostart for Nabby too if your phone offers it.';

  @override
  String get knownHosts => 'Known hosts';

  @override
  String savedHostKeys(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count saved host keys',
      one: '1 saved host key',
      zero: 'No saved host keys',
    );
    return '$_temp0';
  }

  @override
  String get data => 'Data';

  @override
  String get importFromTabby => 'Import from Tabby';

  @override
  String get importFromTabbySubtitle =>
      'Pick config.yaml from Tabby desktop (~/.config/tabby/config.yaml)';

  @override
  String get importSshHosts => 'Import SSH hosts';

  @override
  String get importSshHostsSubtitle =>
      'Tabby, Nabby, Termius, PuTTY, SecureCRT, MobaXterm, OpenSSH, JSON/CSV, or address lists';

  @override
  String get exportBackup => 'Export backup';

  @override
  String get exportBackupSubtitle =>
      'Hosts, known hosts and settings; private keys optional (encrypted)';

  @override
  String get restoreBackup => 'Restore backup';

  @override
  String get about => 'About';

  @override
  String get aboutDescription =>
      'SSH & SFTP client for Android, inspired by Tabby (tabby.sh).';

  @override
  String get checkForUpdates => 'Check for updates';

  @override
  String get openSourceLicenses => 'Open source licenses';

  @override
  String get noSshProfilesFound => 'No SSH profiles found in that file';

  @override
  String importedProfiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Imported $count SSH profiles.',
      one: 'Imported 1 SSH profile.',
    );
    return '$_temp0';
  }

  @override
  String get passwordsAndKeysAgain => 'Passwords and keys must be added again.';

  @override
  String get externalImportSecrets =>
      'Passwords and private keys are never copied from external imports.';

  @override
  String get importSourceWarnings => 'Some source settings need review.';

  @override
  String get chooseImportConflicts =>
      'Choose which existing hosts to update. Hosts you leave unchecked stay unchanged.';

  @override
  String importFailed(String error) {
    return 'Import failed: $error';
  }

  @override
  String backupSavedWithKeys(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Backup saved with $count encrypted keys',
      one: 'Backup saved with 1 encrypted key',
    );
    return '$_temp0';
  }

  @override
  String get backupSaved => 'Backup saved (without passwords and keys)';

  @override
  String exportFailed(String error) {
    return 'Export failed: $error';
  }

  @override
  String get exportBackupTitle => 'Export backup';

  @override
  String get exportBackupHelp =>
      'Anyone with this file can read host details, startup commands, fingerprints and settings. Saved login passwords are excluded.';

  @override
  String get includePrivateKeys => 'Include private keys';

  @override
  String get includePrivateKeysSubtitle =>
      'Your backup passphrase encrypts only the keys and their saved passphrases.';

  @override
  String get backupPassphraseMin => 'Backup passphrase (min 8 characters)';

  @override
  String get repeatPassphrase => 'Repeat passphrase';

  @override
  String get passphraseWarning =>
      'Anyone with this passphrase can use your keys. It cannot be recovered.';

  @override
  String get backupPassphrase => 'Backup passphrase';

  @override
  String get wrongPassphrase => 'Wrong passphrase or corrupt key backup';

  @override
  String get hostKeyConflictsTitle => 'Host key conflicts';

  @override
  String hostKeyConflictsMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count host keys in the backup differ from the saved ones. Replace them?',
      one: '1 host key in the backup differs from the saved one. Replace it?',
    );
    return '$_temp0';
  }

  @override
  String keysRestored(int count) {
    return '$count keys restored';
  }

  @override
  String keysAlreadyPresent(int count) {
    return '$count keys already present';
  }

  @override
  String addedCount(int count) {
    return '$count added';
  }

  @override
  String updatedCount(int count) {
    return '$count updated';
  }

  @override
  String skippedDuplicateCount(int count) {
    return '$count skipped (duplicate)';
  }

  @override
  String needKeyCount(int count) {
    return '$count need a key';
  }

  @override
  String hostKeysReplacedCount(int count) {
    return '$count host keys replaced';
  }

  @override
  String restoreDone(String summary) {
    return 'Restore done: $summary';
  }

  @override
  String get nothingNew => 'nothing new';

  @override
  String restoreFailed(String error) {
    return 'Restore failed: $error';
  }

  @override
  String get noSavedHostKeys => 'No saved host keys';

  @override
  String get forgetHostKeyTitle => 'Forget host key';

  @override
  String forgetAllHostKeysConfirm(String host) {
    return 'Forget all saved keys for $host? You will be asked to verify it next time.';
  }

  @override
  String forgetHostKeyConfirm(String type, String host) {
    return 'Forget the $type key for $host?';
  }

  @override
  String forgetKey(String type) {
    return 'Forget $type';
  }

  @override
  String get forgetAll => 'Forget all';

  @override
  String get editHost => 'Edit host';

  @override
  String get nameOptional => 'Name (optional)';

  @override
  String get required => 'Required';

  @override
  String get groupOptional => 'Group (optional)';

  @override
  String get authAuto => 'Auto';

  @override
  String get authPassword => 'Password';

  @override
  String get authKey => 'Key';

  @override
  String get authInteractive => 'Interactive';

  @override
  String get savedPasswordHint =>
      'Saved securely. Leave empty to keep, type to replace.';

  @override
  String get passwordHint =>
      'Optional. Stored in Android Keystore. Asked on connect if empty.';

  @override
  String get forgetSavedPassword => 'Forget saved password';

  @override
  String get showPassword => 'Show password';

  @override
  String get hidePassword => 'Hide password';

  @override
  String get privateKey => 'Private key';

  @override
  String get selectKeyForKeyAuth => 'Select a key for key auth';

  @override
  String get manageKeys => 'Manage keys';

  @override
  String get jumpHostForwarding => 'Jump host & forwarding';

  @override
  String get jumpHost => 'Jump host (ProxyJump)';

  @override
  String get noneDirect => 'None (direct)';

  @override
  String get startupCommands => 'Startup commands';

  @override
  String get startupCommandsHelp => 'Sent after login, one per line';

  @override
  String get colorScheme => 'Color scheme';

  @override
  String get useGlobalDefault => 'Use global default';

  @override
  String get accentColor => 'Accent color';

  @override
  String get tagColor => 'Tag color';

  @override
  String get advanced => 'Advanced';

  @override
  String get keepalive => 'Keepalive (s, 0=off)';

  @override
  String get timeout => 'Timeout (s)';

  @override
  String get portForward => 'Port forward';

  @override
  String get forwardLocal => 'Local';

  @override
  String get forwardRemote => 'Remote';

  @override
  String get forwardSocks => 'SOCKS';

  @override
  String get forwardLocalHelp =>
      'Listen on this phone, connect from the server.';

  @override
  String get forwardRemoteHelp =>
      'Listen on the server, connect from this phone.';

  @override
  String get forwardDynamicHelp =>
      'SOCKS5 proxy on this phone through the server.';

  @override
  String get bindAddress => 'Bind address';

  @override
  String get targetHost => 'Target host';

  @override
  String get description => 'Description';

  @override
  String get removePortForward => 'Remove port forward';

  @override
  String get generateKey => 'Generate new Ed25519 key';

  @override
  String get importFromFile => 'Import from file';

  @override
  String get pastePrivateKey => 'Paste private key';

  @override
  String get keyName => 'Key name';

  @override
  String get passphraseOptional => 'Passphrase (optional)';

  @override
  String get passphraseHelp =>
      'Leave empty for no passphrase. It is not stored - you will be asked for it when connecting.';

  @override
  String get keyGeneratedHelp =>
      'Key generated. Copy the public key to ~/.ssh/authorized_keys on your server.';

  @override
  String couldNotGenerateKey(String error) {
    return 'Could not generate key: $error';
  }

  @override
  String get keyPassphrase => 'Key passphrase';

  @override
  String get keyEncryptedHelp =>
      'This key is encrypted. Tick Remember to store the passphrase securely.';

  @override
  String keyAlreadyImported(String name) {
    return 'Key already imported as \"$name\"';
  }

  @override
  String keyImported(String name) {
    return 'Key \"$name\" imported';
  }

  @override
  String get couldNotImportKey =>
      'Could not import key: wrong passphrase or unsupported format';

  @override
  String couldNotImportKeyError(String error) {
    return 'Could not import key: $error';
  }

  @override
  String get addKey => 'Add key';

  @override
  String get noKeysHelp =>
      'No keys yet.\nGenerate a new key or import an existing one.\nPrivate keys are kept in the Android Keystore.';

  @override
  String usedByHosts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'used by $count hosts',
      one: 'used by 1 host',
      zero: 'used by no hosts',
    );
    return '$_temp0';
  }

  @override
  String get publicKeyCopied => 'Public key copied';

  @override
  String get renameKey => 'Rename key';

  @override
  String get deleteKeyTitle => 'Delete key';

  @override
  String deleteKeyConfirm(String name) {
    return 'Delete \"$name\"? Hosts using it will lose key auth.';
  }

  @override
  String get copyPublicKey => 'Copy public key';

  @override
  String get sharePublicKey => 'Share public key';

  @override
  String get removeUbuntu => 'Remove Ubuntu';

  @override
  String get removeUbuntuTitle => 'Remove Ubuntu?';

  @override
  String get removeUbuntuMessage =>
      'This deletes the embedded Ubuntu rootfs from \$HOME/linux. SSH hosts and keys are not touched.';

  @override
  String removeFailed(String error) {
    return 'Remove failed: $error';
  }

  @override
  String get ubuntuEmbedded => 'Ubuntu · embedded';

  @override
  String get linuxEnvDescription =>
      'Run Ubuntu inside Nabby with a private proot environment (same idea as Termux `proot-distro login ubuntu`). Files live under \$HOME/linux. SSH sessions stay separate.';

  @override
  String get openLinuxEnv => 'Open Linux env';

  @override
  String get installing => 'Installing…';

  @override
  String get installUbuntu => 'Install Ubuntu library';

  @override
  String get linuxEnvInstallHelp =>
      'proot is bundled with the app. First install only downloads the Ubuntu rootfs into \$HOME/linux (~200–400 MB). Cached downloads resume and keep their checkmarks. SSH is untouched.';

  @override
  String get tips => 'Tips';

  @override
  String get tipLocalTerminal =>
      'Use Local Terminal for a quick Android shell without Ubuntu.';

  @override
  String get tipLinuxEnvPersists =>
      'Linux env keeps packages and files after you close the tab.';

  @override
  String get tipAptPackages =>
      'Need apt packages? Open Linux env, then run apt update && apt install …';

  @override
  String get requirements => 'Requirements';

  @override
  String get ubuntuReady => 'Ubuntu ready';

  @override
  String get setupFailed => 'Setup failed';

  @override
  String get checking => 'Checking…';

  @override
  String get notInstalled => 'Not installed';

  @override
  String get linuxEnvReadySubtitle =>
      'Stored in \$HOME/linux · tap Open for proot-distro login ubuntu';

  @override
  String get linuxEnvInstallSubtitle =>
      'Install once (resumable). SSH is never modified.';

  @override
  String colorSchemesTitle(int count) {
    return 'Color schemes ($count)';
  }

  @override
  String get searchSchemes => 'Search schemes';

  @override
  String get followAppScheme => 'Follow the app-wide terminal scheme';

  @override
  String get pasteMultipleLinesTitle => 'Paste multiple lines?';

  @override
  String pasteMultipleLinesMessage(int count) {
    return 'You are about to paste $count lines. They may run as commands.';
  }

  @override
  String get nothingSelected => 'Nothing selected. Long-press to select text.';

  @override
  String get copied => 'Copied';

  @override
  String disconnectFrom(String name) {
    return 'Disconnect from $name?';
  }

  @override
  String get openNewTab => 'Open new tab';

  @override
  String get androidShellSubtitle => 'Android shell · Termux-style';

  @override
  String get linuxEnvTabSubtitle => 'Ubuntu · proot-distro login';

  @override
  String duplicateTabNamed(String name) {
    return 'Duplicate \"$name\"';
  }

  @override
  String get noOpenSessions => 'No open sessions';

  @override
  String get dragToSelect => 'Drag to select';

  @override
  String cannotListPath(String path) {
    return 'Connected, but cannot list $path';
  }

  @override
  String get connectionLost => 'Connection lost';

  @override
  String connectionLostWithError(String error) {
    return 'Connection lost: $error';
  }

  @override
  String cannotOpenPath(String path, String error) {
    return 'Cannot open $path: $error';
  }

  @override
  String savedTo(String path) {
    return 'Saved to $path';
  }

  @override
  String get incompleteTransfer =>
      'The transfer stopped before all the data arrived.';

  @override
  String savedFile(String name) {
    return 'Saved $name';
  }

  @override
  String downloadFailed(String error) {
    return 'Download failed: $error';
  }

  @override
  String failedWithError(String error) {
    return 'Failed: $error';
  }

  @override
  String get cannotEditUnknownSize => 'Cannot edit: unknown file size';

  @override
  String get fileTooLargeToEdit => 'File too large to edit here (max 2 MB)';

  @override
  String cannotOpenFile(String error) {
    return 'Cannot open file: $error';
  }

  @override
  String get notTextFileBinary => 'Not a text file (contains binary data)';

  @override
  String get notTextFileUtf8 => 'Not a text file (invalid UTF-8)';

  @override
  String get overwriteTitle => 'Overwrite';

  @override
  String fileExistsReplace(String name) {
    return '\"$name\" already exists. Replace it?';
  }

  @override
  String uploadFailed(String name, String error) {
    return 'Upload of $name failed: $error';
  }

  @override
  String get newFolder => 'New folder';

  @override
  String get newFile => 'New file';

  @override
  String get permissionsOctal => 'Permissions (octal)';

  @override
  String get invalidMode => 'Invalid mode';

  @override
  String folderTooDeep(String path) {
    return 'Folder nested too deep: $path';
  }

  @override
  String cannotListWithError(String path, String error) {
    return 'Cannot list $path: $error';
  }

  @override
  String cannotDeleteWithError(String path, String error) {
    return 'Cannot delete $path: $error';
  }

  @override
  String get kindLink => 'link';

  @override
  String get kindFolder => 'folder';

  @override
  String get kindFile => 'file';

  @override
  String deleteFolderConfirm(String name) {
    return 'Delete folder \"$name\" and everything inside it?';
  }

  @override
  String deleteFileConfirm(String kind, String name) {
    return 'Delete $kind \"$name\"?';
  }

  @override
  String get someItemsNotDeleted => 'Some items could not be deleted';

  @override
  String get downloadToNabby => 'Download to Download/Nabby';

  @override
  String get openWithShare => 'Open with / share';

  @override
  String get renameMove => 'Rename / move';

  @override
  String get permissions => 'Permissions';

  @override
  String get copyPath => 'Copy path';

  @override
  String get pathCopied => 'Path copied';

  @override
  String get upOneFolder => 'Up one folder';

  @override
  String get closeSftp => 'Close SFTP';

  @override
  String get home => 'Home';

  @override
  String get goToPath => 'Go to path';

  @override
  String get emptyFolder => 'This folder is empty';

  @override
  String get showHiddenFiles => 'Show hidden files';

  @override
  String get sortByName => 'Sort by name';

  @override
  String get sortBySize => 'Sort by size';

  @override
  String get sortByDate => 'Sort by date';

  @override
  String get copyCurrentPath => 'Copy current path';

  @override
  String get discardChangesTitle => 'Discard changes?';

  @override
  String get discardChangesMessage => 'You have unsaved changes.';

  @override
  String get saved => 'Saved';

  @override
  String saveFailed(String error) {
    return 'Save failed: $error';
  }

  @override
  String get hostKeyChangedTitle => 'Host key has changed!';

  @override
  String get unknownHostKeyTitle => 'Unknown host key';

  @override
  String get hostKeyChangedWarning =>
      'The host key for this server differs from the one saved before. Someone could be intercepting your connection (man-in-the-middle), or the server was reinstalled. Only continue if you know why it changed.';

  @override
  String hostLabel(String host) {
    return 'Host: $host';
  }

  @override
  String keyTypeLabel(String type) {
    return 'Key type: $type';
  }

  @override
  String get fingerprintLabel => 'Fingerprint:';

  @override
  String get previouslySavedLabel => 'Previously saved:';

  @override
  String get acceptOnce => 'Accept once';

  @override
  String get acceptAndSave => 'Accept & save';

  @override
  String get reject => 'Reject';

  @override
  String get passwordMustNotBeEmpty => 'Password must not be empty';

  @override
  String get passwordsDoNotMatch => 'Passwords do not match';

  @override
  String get changePasswordTitle => 'Change password';

  @override
  String get currentPassword => 'Current password';

  @override
  String get newPassword => 'New password';

  @override
  String get confirmNewPassword => 'Confirm new password';

  @override
  String get change => 'Change';

  @override
  String get confirmItIsYou => 'Confirm it is you';

  @override
  String get chooseHost => 'Choose a host from the results.';

  @override
  String get saveAndConnect => 'Save & connect';

  @override
  String get saveHost => 'Save host';

  @override
  String get invalidHost => 'Enter a hostname or IP address.';

  @override
  String get invalidUsername => 'Check the username.';

  @override
  String applyAddress(String address) {
    return 'Use $address';
  }

  @override
  String get passwordWillReset =>
      'Changing the server or username removes the saved password.';

  @override
  String get passwordRemoved =>
      'The saved password will be removed when you save.';

  @override
  String get undo => 'Undo';

  @override
  String get resumeSession => 'Resume session';

  @override
  String get sessions => 'Sessions';

  @override
  String get connected => 'Connected';

  @override
  String get connecting => 'Connecting…';

  @override
  String get disconnected => 'Disconnected';

  @override
  String get connectionFailed => 'Connection failed';

  @override
  String get disconnectAll => 'Disconnect all';

  @override
  String get disconnectAllConfirm =>
      'Close every tab, including local shells and file transfers?';

  @override
  String get newConnection => 'Open new terminal';

  @override
  String get copyAddress => 'Copy address';

  @override
  String hostActions(String name) {
    return 'Actions for $name';
  }

  @override
  String recentUse(String date) {
    return 'Last used $date';
  }

  @override
  String get today => 'Today';

  @override
  String get yesterday => 'Yesterday';

  @override
  String get onDevice => 'On this device';

  @override
  String get searchHosts => 'Search hosts';

  @override
  String get searchFiles => 'Search this folder';

  @override
  String get noFileMatches => 'No matching files or folders';

  @override
  String get findInTerminal => 'Find in terminal';

  @override
  String get previousMatch => 'Previous match';

  @override
  String get nextMatch => 'Next match';

  @override
  String get noMatches => 'No matches';

  @override
  String get closeSearch => 'Close search';

  @override
  String get restart => 'Restart';

  @override
  String get clipboardEmpty => 'The clipboard has no text.';

  @override
  String get sessionChanged =>
      'The active session changed. Paste again in the intended tab.';

  @override
  String passwordForHost(String address) {
    return 'Password for $address';
  }

  @override
  String passphraseForKey(String name) {
    return 'Passphrase for “$name”';
  }

  @override
  String get wrongKeyPassphrase => 'Incorrect passphrase. Try again.';

  @override
  String get authenticationRetry => 'Authentication failed. Try again.';

  @override
  String get addressSaved => 'Quick connect saves this address to Hosts.';

  @override
  String get newSession => 'New session';

  @override
  String get openSession => 'Open session';

  @override
  String get terminalSearchHint => 'Find text';

  @override
  String get remoteChanged =>
      'The file changed on the server. Reopen it before saving. Your draft is still here.';

  @override
  String get uploadConflict =>
      'The destination changed. Refresh the folder and try again.';

  @override
  String get cannotReplaceType =>
      'Choose a different filename. This path is a folder or link.';

  @override
  String get invalidFilename => 'Invalid filename';

  @override
  String get transfers => 'Transfers';

  @override
  String get transferComplete => 'Transfer complete';

  @override
  String get transferInProgress =>
      'A transfer is still running. Closing this tab will interrupt it.';

  @override
  String get transferBusy => 'An upload is already running.';

  @override
  String get folderActions => 'Folder options';

  @override
  String get dismiss => 'Dismiss';

  @override
  String get fileOpenFailed => 'Couldn’t open the selected file.';

  @override
  String get copyDraft => 'Copy draft';

  @override
  String get draftCopied => 'Draft copied';

  @override
  String get unsupportedBackup => 'Choose a valid Nabby backup.';

  @override
  String get finalizeDownloadError =>
      'Couldn’t save the download. Check the location and available space.';

  @override
  String fileSizeLimit(int count) {
    return 'Choose a file smaller than $count MB.';
  }

  @override
  String get newFolderHint => 'Folder name';

  @override
  String get refresh => 'Refresh';

  @override
  String get preferencesError => 'Couldn’t save this setting. Try again.';

  @override
  String get reviewImport => 'Review import';

  @override
  String get reviewRestore => 'Review backup';

  @override
  String get reviewHint => 'Only use files from a source you trust.';

  @override
  String importNewHosts(int count) {
    return 'New hosts ($count)';
  }

  @override
  String importUpdates(int count) {
    return 'Update saved hosts ($count)';
  }

  @override
  String importKeys(int count) {
    return 'New private keys ($count)';
  }

  @override
  String includeCommands(int count) {
    return 'Include startup commands and port forwards ($count)';
  }

  @override
  String get commandsWarning => 'These run automatically when you connect.';

  @override
  String importKnown(int count) {
    return 'Trust new server fingerprints ($count)';
  }

  @override
  String replaceKnown(int count) {
    return 'Replace changed fingerprints ($count)';
  }

  @override
  String get fingerprintWarning =>
      'Verify these fingerprints with the server owner first.';

  @override
  String get importPreferences => 'Apply the saved settings';

  @override
  String get preferencesRestored => 'Settings restored';

  @override
  String importedFingerprints(int count) {
    return 'Server fingerprints saved ($count)';
  }

  @override
  String importJumpMissing(int count) {
    return 'Missing jump hosts ($count). These connections will be direct.';
  }

  @override
  String get importUnavailable =>
      'Can’t read this file. Check the format and try again.';

  @override
  String get importWriteFailed =>
      'Couldn’t finish saving. Check the imported items before retrying.';

  @override
  String get exportUnavailable =>
      'Couldn’t create the backup. Check device storage and access to your keys.';

  @override
  String get preparingBackup => 'Preparing backup…';

  @override
  String get readingFile => 'Reading file…';

  @override
  String get importingData => 'Saving imported data…';

  @override
  String get keyProcessing => 'Processing key…';

  @override
  String get credentialNotSaved =>
      'Couldn’t remember this credential on your device.';

  @override
  String get publicKeyLabel => 'Public key';

  @override
  String get keyCreationFailed =>
      'Couldn’t generate or save the key. Check your device storage and try again.';

  @override
  String get keyActionFailed => 'Couldn’t complete this key action. Try again.';

  @override
  String get allowPasteKey => 'Paste your OpenSSH or PEM private key.';

  @override
  String get hostSaveFailed =>
      'Couldn’t save this host. Check device storage and try again.';

  @override
  String get changeSearch => 'Try another name or clear the filters.';

  @override
  String get hostPasswordFailed =>
      'Host saved. The password change couldn’t be saved.';

  @override
  String get hostActionFailed => 'Couldn’t update this host. Please try again.';

  @override
  String get hostKeySaveFailed =>
      'Couldn’t save this fingerprint. Verify it again next time.';

  @override
  String get backupPassphraseMismatch => 'Passphrases don’t match.';

  @override
  String get backupPassphraseShort => 'Use at least 8 characters.';

  @override
  String get updateBusy => 'An update check or download is in progress.';

  @override
  String get updatesViaPlay => 'Updates are available through Google Play.';

  @override
  String get updateCheckFailed =>
      'Couldn’t check for updates. Try again later.';

  @override
  String get updateLatest => 'You have the latest version.';

  @override
  String get updateAvailable => 'Update available';

  @override
  String get updateReady => 'Update ready';

  @override
  String get updateReview => 'Review';

  @override
  String get updateDownload => 'Download';

  @override
  String get updateInBackground =>
      'Download the update in the background? You can keep using Nabby until you choose to restart.';

  @override
  String get updateRestart => 'Restart Nabby to install the update?';

  @override
  String get updateRestartWithTabs =>
      'Restarting closes all tabs and stops file transfers. Save your work before installing the update.';

  @override
  String get updateFailed =>
      'Couldn’t install the update. Try again from Google Play.';

  @override
  String get updateOnPlay => 'An update is available on Google Play.';

  @override
  String cancelTransfer(String name) {
    return 'Cancel transfer of $name';
  }

  @override
  String get cancellingTransfer => 'Cancelling…';

  @override
  String get transferCancelled => 'Transfer cancelled';

  @override
  String get finishingTransfer => 'Finishing…';

  @override
  String transferSpeed(String size) {
    return '$size/s';
  }
}
