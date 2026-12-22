import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/material.dart';
import 'package:nabby/models/profile.dart';
import 'package:nabby/services/session.dart';
import 'package:nabby/services/sftp_files.dart';
import 'package:nabby/ui/sftp_browser.dart';

SftpName entry(String name, {int? size, bool folder = false, int? date}) =>
    SftpName(
      filename: name,
      longname: name,
      attr: SftpFileAttrs(
        mode: SftpFileMode.value(folder ? 0x41ed : 0x81a4),
        size: size,
        modifyTime: date,
      ),
    );

final files = [
  entry('logs', folder: true, date: 1755549300),
  entry('public', folder: true, date: 1755399400),
  entry('releases', folder: true, date: 1755508200),
  entry('.config', folder: true, date: 1755508200),
  entry('deploy.sh', size: 5782, date: 1755508200),
  entry('.env', size: 84, date: 1755508300),
  entry('README.md', size: 3296, date: 1755508500),
  entry('app.yaml', size: 2048, date: 1755528500),
  entry('archive.tar.gz', size: 11340000, date: 1754858500),
];

class SampleDirectory extends StatefulWidget {
  const SampleDirectory({
    super.key,
    required this.session,
    this.onAction,
    this.transfers,
  });
  final SftpSession session;
  final ValueChanged<String>? onAction;
  final Widget? transfers;

  @override
  State<SampleDirectory> createState() => _SampleDirectoryState();
}

class _SampleDirectoryState extends State<SampleDirectory> {
  String path = '/srv/web';
  void open(String value) => setState(() => path = value);

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: SftpBrowser(
        profile: widget.session.profile,
        session: widget.session,
        path: path,
        home: '/home/admin',
        items: path == '/srv/web' ? files : const [],
        loading: false,
        uploading: false,
        onOpen: open,
        onGoTo: () => widget.onAction?.call('path'),
        onRefresh: () async => widget.onAction?.call('refresh'),
        onTap: (entry) => entry.attr.isDirectory
            ? open(joinPath(path, entry.filename))
            : widget.onAction?.call(entry.filename),
        onActions: (entry) => widget.onAction?.call(entry.filename),
        onNewFolder: () => widget.onAction?.call('folder'),
        onNewFile: () => widget.onAction?.call('file'),
        onUpload: () => widget.onAction?.call('upload'),
        transfers: widget.transfers,
      ),
    ),
  );
}

SftpSession sampleFilesSession() => SftpSession(
  SshProfile(name: 'Web server', user: 'admin', host: 'web.example.net'),
)..state = SessionState.connected;
