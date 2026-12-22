# Nabby privacy policy

Last updated December 22, 2026

Nabby is an Android SSH and SFTP client from Black Ring Security. You can use it without a Nabby account. The app has no advertising, analytics or tracking SDKs. Black Ring Security does not operate a relay or a cloud sync service for your connections.

## What stays on your device

- Nabby stores host names, addresses, usernames, recent connections, startup commands, port forwards, last SFTP folders, public key details, trusted host fingerprints and settings in app storage.
- Saved login passwords, private keys and remembered key passphrases use Android Keystore-backed secure storage.
- The local shell and optional Ubuntu environment can create files in app storage. Terminal history for open tabs stays in memory. Shells and remote systems may also maintain their own history.
- If you enable app lock, Android handles authentication. Nabby receives the result. Locking the screen leaves open sessions running.

## Where network traffic goes

Nabby connects to the SSH servers and jump hosts you select. The servers receive the information needed to authenticate you and process your commands or file operations. Private-key authentication uses the key locally. Port forwarding and commands you run can contact additional destinations.

Installing Ubuntu downloads a filesystem from the Termux proot-distro releases on GitHub. Nabby also checks Google Play for app updates. Those services receive the network requests needed to provide downloads and updates.

## Files and backups

The system picker lets you select files to import or upload and choose where to export a backup. On supported Android versions, SFTP downloads go to the Nabby folder in Downloads. You can also send files or public keys to apps you choose through Android sharing.

**The JSON backup contains readable host details, startup commands, forwarding rules, trusted fingerprints and settings.** Saved SSH login passwords are excluded. Anything you type into a startup command is part of that command and will be visible in the file.

If you choose **Include private keys**, Nabby encrypts the private keys and their remembered key passphrases with the backup passphrase. The other fields remain readable. Keep the file and the passphrase private. Nabby cannot recover a forgotten backup passphrase.

## Notifications and background activity

When background sessions are enabled, Nabby uses a foreground service, a wake lock and a notification showing the number of active sessions. A disconnect alert can show the host name unless app lock is enabled. Android controls notification permissions. The separate screen setting can keep your display awake while you work.

## Removing data

You can delete individual hosts, keys and trusted fingerprints in the app. Clearing app storage or uninstalling Nabby removes its private data on this device. Exported backups, downloads, copies shared with other apps and files on remote servers must be removed separately.

## Audience and contact

Nabby is a technical tool for people who manage computers and servers. It is not directed at children.

Contact Black Ring Security through [GitHub Issues](https://github.com/Black-Ring-Security/nabby/issues) for general questions or [report a security issue privately](https://github.com/Black-Ring-Security/nabby/security/advisories/new). Please leave credentials and private files out of reports.
