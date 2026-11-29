import base64
import hashlib
import re
import zlib
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MAIN = ROOT / 'src' / 'Binder.ahk'


def resource_class(version):
    paths = [ROOT / 'CHANGELOG.md']
    paths += sorted((ROOT / 'rules').glob('*'))
    paths += sorted((ROOT / 'configs').glob('*.txt'))
    paths += sorted((ROOT / 'assets').glob('*'))
    paths += [ROOT / 'lib' / name for name in ['ReportWorker.ahk', 'ReportDetector.ahk', 'UpdateWorker.ps1', 'InstallUpdate.ps1', 'RulesWorker.ps1', 'ForumParser.cs']]
    paths += sorted((ROOT / 'lib' / 'vendor').glob('*'))
    data = [(p.relative_to(ROOT).as_posix(), p.read_bytes()) for p in paths if p.is_file()]
    fingerprint = hashlib.sha256(b''.join(path.encode() + content for path, content in data)).hexdigest()[:12]
    lines = ["class Resources {", "    static standalone := true", "    static AppDir := A_ScriptDir", f"    static root := A_ScriptDir '\\data\\runtime\\{version}-{fingerprint}'", "    static Get(path) {", "        return this.root '\\' StrReplace(path, '/', '\\')", "    }", "    static Prepare() {"]
    for path, content in data:
        encoded = base64.b64encode(content).decode()
        chunks = [encoded[i:i+8000] for i in range(0, len(encoded), 8000)]
        expression = ('\n            . ').join("'" + part + "'" for part in chunks)
        lines.append(f"        this.Extract('{path}', {zlib.crc32(content)}, {expression})")
    lines += ["    }", "    static Extract(path, checksum, encoded) {", "        target := this.Get(path)", "        if FileExist(target) {", "            content := FileRead(target, 'RAW')", "            if DllCall('ntdll\\RtlComputeCrc32', 'uint', 0, 'ptr', content, 'uint', content.Size, 'uint') = checksum", "                return", "        }", "        SplitPath target, , &directory", "        DirCreate directory", "        if !DllCall('crypt32\\CryptStringToBinaryW', 'str', encoded, 'uint', 0, 'uint', 1, 'ptr', 0, 'uint*', &length := 0, 'ptr', 0, 'ptr', 0)", "            throw Error('Не удалось подготовить ресурсы')", "        decoded := Buffer(length)", "        if !DllCall('crypt32\\CryptStringToBinaryW', 'str', encoded, 'uint', 0, 'uint', 1, 'ptr', decoded, 'uint*', &length, 'ptr', 0, 'ptr', 0)", "            throw Error('Не удалось распаковать ресурсы')", "        if DllCall('ntdll\\RtlComputeCrc32', 'uint', 0, 'ptr', decoded, 'uint', decoded.Size, 'uint') != checksum", "            throw Error('Ресурс повреждён')", "        stream := FileOpen(target, 'w')", "        stream.RawWrite(decoded)", "        stream.Close()", "    }", "}"]
    return '\n'.join(lines)


def build(destination=None):
    source = MAIN.read_text(encoding='utf-8-sig')
    version = re.search(r"this.version := '([0-9.]+)'", source)[1]
    included = set()

    def inline(match):
        relative = (MAIN.parent / match[1].replace('\\', '/')).resolve().relative_to(ROOT).as_posix()
        if relative in included:
            return ''
        included.add(relative)
        if relative == 'lib/Resources.ahk':
            return resource_class(version)
        content = (ROOT / relative).read_text(encoding='utf-8-sig')
        if re.search(r'^#Include', content, re.M):
            raise ValueError('Вложенное подключение не поддерживается: ' + relative)
        return content

    result = re.sub(r'^#Include\s+([^\r\n]+)', inline, source, flags=re.M)
    destination = Path(destination) if destination else ROOT / 'outputs' / 'Binder-by-Hatiksu.ahk'
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(result, encoding='utf-8-sig')
    if destination.parent == ROOT / 'outputs':
        bridge = destination.parent / f'Binder-by-Hatiksu-v{version}.zip'
        with zipfile.ZipFile(bridge, 'w', zipfile.ZIP_DEFLATED) as archive:
            prefix = f'Binder-by-Hatiksu-v{version}/'
            archive.writestr(prefix + 'Binder by Hatiksu.ahk', destination.read_bytes())
            archive.write(ROOT / 'lib' / 'UpdateWorker.ps1', prefix + 'lib/UpdateWorker.ps1')
    print(f'{destination.name}: {destination.stat().st_size} байт, версия {version}')
    return destination


if __name__ == '__main__':
    import sys
    build(sys.argv[1] if len(sys.argv) > 1 else None)
