import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/models/profile.dart';
import 'package:nabby/services/ssh_import.dart';

void main() {
  test(
    'imports OpenSSH config defaults, forwards, identity warnings and jumps',
    () {
      final result = SshImport.parse('''
Host *
  ServerAliveInterval 45
  User deploy
Host bastion
  HostName jump.example
Host app db
  HostName internal.example
  Port 2200
  ProxyJump bastion
  LocalForward 127.0.0.1:8080 127.0.0.1:80
  IdentityFile ~/.ssh/work_ed25519
''', fileName: 'config');
      expect(result.source, SshImportSource.openssh);
      expect(result.profiles, hasLength(3));
      final app = result.profiles.firstWhere((p) => p.name == 'app');
      expect(app.host, 'internal.example');
      expect(app.port, 2200);
      expect(app.user, 'deploy');
      expect(
        app.jumpHostId,
        result.profiles.firstWhere((p) => p.name == 'bastion').id,
      );
      expect(app.forwards.single.label, contains('L 127.0.0.1:8080'));
      expect(result.warnings, contains(contains('IdentityFile')));
    },
  );

  test('imports common JSON and CSV exports without credentials', () {
    final json = SshImport.parse('''
{"connections":[{"name":"Production","host":"prod.example","port":2222,"username":"ops","password":"secret"}]}
''');
    expect(json.profiles.single.address, 'ops@prod.example:2222');
    expect(json.profiles.single.auth, AuthType.auto);

    final csv = SshImport.parse(
      'name,host,port,username,group\nWeb,web.example,22,admin,Work\n',
    );
    expect(csv.source, SshImportSource.csv);
    expect(csv.profiles.single.group, 'Work');
    expect(csv.profiles.single.address, 'admin@web.example');
  });

  test('imports SSH URI and address lists', () {
    final result = SshImport.parse('''
# exported from another client
ssh://admin@[2001:db8::4]:2200
ops@server.example:2222
''');
    expect(result.source, SshImportSource.uriList);
    expect(result.profiles.map((p) => p.address), [
      'admin@[2001:db8::4]:2200',
      'ops@server.example:2222',
    ]);
  });

  test('detects Tabby YAML and preserves migration notes', () {
    final result = SshImport.parse('''
profiles:
  - type: ssh
    id: app
    name: App
    options:
      host: app.example
      user: deploy
      jumpHost: missing
      auth: publicKey
''');
    expect(result.source, SshImportSource.tabby);
    expect(result.profiles.single.host, 'app.example');
    expect(result.unresolvedJumps, 1);
    expect(result.keyLogins, 1);
    expect(result.warnings, hasLength(2));
  });

  test('imports Termius JSON with folders and drops secrets', () {
    final result = SshImport.parse(
      '{"folders":[{"id":"prod","name":"Production"}],"hosts":['
      '{"label":"API","address":"api.example","port":2222,'
      '"username":"ops","folderId":"prod","password":"secret"}]}',
      fileName: 'termius-export.json',
    );
    expect(result.source, SshImportSource.termius);
    expect(result.profiles.single.name, 'API');
    expect(result.profiles.single.group, 'Production');
    expect(result.profiles.single.address, 'ops@api.example:2222');
  });

  test('imports PuTTY registry sessions and port forwards', () {
    final result = SshImport.parse('''
Windows Registry Editor Version 5.00
[HKEY_CURRENT_USER\\Software\\SimonTatham\\PuTTY\\Sessions\\Production]
"HostName"="prod.example"
"PortNumber"=dword:000008ae
"UserName"="ops"
"PublicKeyFile"="C:\\\\keys\\\\prod.ppk"
"PortForwardings"="L8080=127.0.0.1:80"
''', fileName: 'putty.reg');
    expect(result.source, SshImportSource.putty);
    final profile = result.profiles.single;
    expect(profile.address, 'ops@prod.example:2222');
    expect(profile.forwards.single.label, contains('L 127.0.0.1:8080'));
    expect(result.warnings, contains(contains('key file')));
  });

  test('imports SecureCRT and MobaXterm session exports', () {
    final secureCrt = SshImport.parse('''
S:"Hostname"=secure.example
D:"Port"=000008ae
S:"Username"=admin
S:"Session Name"=Secure production
S:"PublicKeyFile"=/home/admin/.ssh/id_ed25519
''', fileName: 'production.ini');
    expect(secureCrt.source, SshImportSource.securecrt);
    expect(secureCrt.profiles.single.address, 'admin@secure.example:2222');
    expect(secureCrt.warnings, contains(contains('key file')));

    final moba = SshImport.parse('''
[Bookmarks]
Production=ssh -p 2200 ops@moba.example
''', fileName: 'MobaXterm.mxtsessions');
    expect(moba.source, SshImportSource.mobaxterm);
    expect(moba.profiles.single.address, 'ops@moba.example:2200');

    final encodedMoba = SshImport.parse('''
[Bookmarks]
Encoded=#109#0%encoded.example%2222%deploy%0%0%
''', fileName: 'MobaXterm.mxtsessions');
    expect(encodedMoba.profiles.single.address, 'deploy@encoded.example:2222');
  });
}
