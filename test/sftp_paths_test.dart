import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/ui/sftp_screen.dart';

void main() {
  test('joinPath', () {
    expect(joinPath('/home/me', 'file.txt'), '/home/me/file.txt');
    expect(joinPath('/home/me/', 'file.txt'), '/home/me/file.txt');
    expect(joinPath('/', 'etc'), '/etc');
    expect(joinPath('/var/log', 'syslog'), '/var/log/syslog');
  });

  test('parentPath', () {
    expect(parentPath('/home/me/file.txt'), '/home/me');
    expect(parentPath('/home'), '/');
    expect(parentPath('/'), '/');
    expect(parentPath(''), '/');
    expect(parentPath('/home/me/'), '/home');
  });

  test('formatSize', () {
    expect(formatSize(null), '');
    expect(formatSize(0), '0 B');
    expect(formatSize(900), '900 B');
    expect(formatSize(1024), '1.0 KB');
    expect(formatSize(1536), '1.5 KB');
    expect(formatSize(10 * 1024 * 1024), '10 MB');
  });
}
