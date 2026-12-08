import hashlib
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HELPER = ROOT / 'lib' / 'InstallUpdate.ps1'
TAG = 'v0.12.0'
NEW = "#Requires AutoHotkey v2.0\nthis.version := '0.12.0'\n"


class InstallTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(dir=ROOT / 'work', prefix='installer-')
        self.base = Path(self.temp.name)
        self.app = self.base / 'app'
        self.folder = self.base / 'download'
        (self.app / 'data').mkdir(parents=True)
        self.folder.mkdir()
        (self.app / 'data' / 'profile.txt').write_text('личные данные', encoding='utf-8')
        self.main = self.app / 'Binder by Hatiksu.ahk'
        self.main.write_text('old script', encoding='utf-8')

    def tearDown(self):
        self.temp.cleanup()

    def package(self, extra=None):
        entries = {'Binder by Hatiksu.ahk': NEW, 'README.md': 'new readme', 'lib/UpdateWorker.ps1': 'worker'}
        if extra:
            entries.update(extra)
        archive = self.folder / 'package.zip'
        with zipfile.ZipFile(archive, 'w') as stream:
            for name, text in entries.items():
                stream.writestr('Binder-by-Hatiksu-v0.12.0/' + name, text)
        self.checksum(archive)

    def checksum(self, path):
        Path(str(path) + '.sha256').write_text(hashlib.sha256(path.read_bytes()).hexdigest())

    def run_install(self, single=False, lock=None):
        arguments = ['powershell.exe', '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass']
        parameters = ['-Folder', str(self.folder), '-Root', str(self.app), '-Tag', TAG, '-Ahk', 'unused', '-NoRestart']
        if single:
            parameters += ['-Package', 'Single']
        if lock:
            runner = self.base / 'locked.ps1'
            quote = lambda value: "'" + str(value).replace("'", "''") + "'"
            command = '& ' + quote(HELPER) + ' ' + ' '.join(quote(arg) if not arg.startswith('-') else arg for arg in parameters)
            runner.write_text("$lock = [IO.File]::Open(" + quote(lock) + ", 'Open', 'ReadWrite', 'None')\ntry { " + command + " } finally { $lock.Dispose() }", encoding='utf-8-sig')
            arguments += ['-File', str(runner)]
        else:
            arguments += ['-File', str(HELPER)] + parameters
        result = subprocess.run(arguments, capture_output=True, text=True, errors='replace', timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.app / 'data' / 'profile.txt').read_text(encoding='utf-8'), 'личные данные')

    def test_zip_install_preserves_data_and_backup(self):
        self.package()
        self.run_install()
        self.assertEqual(self.main.read_text(encoding='utf-8'), NEW)
        backups = list((self.app / 'data' / 'update-backups').glob('*/Binder by Hatiksu.ahk'))
        self.assertEqual(backups[0].read_text(), 'old script')

    def test_partial_failure_rolls_back_existing_and_new_files(self):
        (self.app / 'lib').mkdir()
        locked = self.app / 'lib' / 'UpdateWorker.ps1'
        locked.write_text('old worker')
        self.package()
        self.run_install(lock=locked)
        self.assertEqual(self.main.read_text(), 'old script')
        self.assertFalse((self.app / 'README.md').exists())
        self.assertTrue((self.folder / 'install-error.txt').exists())

    def test_archive_cannot_write_data_or_escape_root(self):
        for name in ['data/profile.txt', '../outside.txt']:
            self.package({name: 'untrusted'})
            self.run_install()
            self.assertEqual(self.main.read_text(), 'old script')
            self.assertFalse((self.base / 'outside.txt').exists())

    def test_bad_checksum_does_not_replace_script(self):
        self.package()
        (self.folder / 'package.zip.sha256').write_text('0' * 64)
        self.run_install()
        self.assertEqual(self.main.read_text(), 'old script')

    def test_single_file_replacement_and_renamed_script(self):
        renamed = self.app / 'My Binder.ahk'
        self.main.rename(renamed)
        source = NEW + 'class Resources {\nstatic standalone := true\n}\n'
        archive = self.folder / 'package.ahk'
        archive.write_text(source, encoding='utf-8')
        self.checksum(archive)
        result = subprocess.run(['powershell.exe', '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', str(HELPER), '-Folder', str(self.folder), '-Root', str(self.app), '-ScriptPath', str(renamed), '-Tag', TAG, '-Ahk', 'unused', '-Package', 'Single', '-NoRestart'], capture_output=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(renamed.read_text(encoding='utf-8'), source)
        self.assertFalse(self.main.exists())

    def test_explicit_rollback_disables_old_startup_install(self):
        source = NEW + 'class Resources {\nstatic standalone := true\n}\nthis.Check(true)\n'
        archive = self.folder / 'package.ahk'
        archive.write_text(source, encoding='utf-8')
        self.checksum(archive)
        result = subprocess.run(['powershell.exe', '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', str(HELPER), '-Folder', str(self.folder), '-Root', str(self.app), '-ScriptPath', str(self.main), '-Tag', TAG, '-Ahk', 'unused', '-Package', 'Single', '-Rollback', '-NoRestart'], capture_output=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr)
        installed = self.main.read_text(encoding='utf-8-sig')
        self.assertIn('this.Check(false)', installed)
        self.assertNotIn('this.Check(true)', installed)
        self.assertEqual((self.app / 'data/profile.txt').read_text(encoding='utf-8'), 'личные данные')


if __name__ == '__main__':
    unittest.main()
