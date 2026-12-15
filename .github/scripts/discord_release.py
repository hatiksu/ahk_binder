import base64
import shutil
import subprocess
import tempfile
import uuid
from datetime import datetime, timedelta, timezone
import json
import os
import re
import sys
import time
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import quote, urlparse, urlunparse, parse_qsl, urlencode
from urllib.request import Request, urlopen
SUPPORT = 'https://discord.gg/HhEAgE3XGZ'

def download_asset(release):
    assets = [a for a in release.get('assets', []) if a.get('state') == 'uploaded']
    single = next((a for a in assets if a['name'] == 'Binder-by-Hatiksu.ahk'), None)
    if single:
        return single
    version = release['tag_name'].removeprefix('v').split('.')
    if len(version) == 3 and all(part.isdigit() for part in version) and tuple(map(int, version)) >= (0, 12, 0):
        return None
    return next((a for a in assets if a['name'].startswith('Binder-by-Hatiksu-v') and a['name'].endswith('.zip')), None)


def banner(version):
    if not re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+', version):
        raise ValueError('Некорректный номер версии')
    chrome = shutil.which('google-chrome') or shutil.which('chrome') or r'C:\Program Files\Google\Chrome\Application\chrome.exe'
    template = Path(__file__).with_name('banner.html').read_text(encoding='utf-8')
    logo = (Path(__file__).resolve().parents[2] / 'assets/Binder.png').read_bytes()
    html = template.replace('LOGO', 'data:image/png;base64,' + base64.b64encode(logo).decode()).replace('VERSION', version)
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        page = Path(tmp).resolve() / 'banner.html'
        image = page.with_suffix('.png')
        page.write_text(html, encoding='utf-8')
        env = {k: v for k, v in os.environ.items() if k not in ('DISCORD_WEBHOOK_URL', 'GH_TOKEN')}
        subprocess.run([chrome, '--headless', '--disable-gpu', '--disable-background-networking',
                        '--no-first-run', '--user-data-dir=' + str(page.parent / 'chrome'),
                        '--window-size=516,113', '--force-device-scale-factor=2',
                        '--screenshot=' + str(image), page.as_uri()], env=env, check=True, timeout=40)
        return image.read_bytes()


def payload(release):
    version = release['tag_name'].removeprefix('v')
    body = re.sub(r'\[Поддержка в Discord\]\([^)]*\)\.?', '', release.get('body') or '')
    lines = [re.sub(r'^(?:[-*•]|\d+\.|#{1,6})\s+', '', line.strip()) for line in body.splitlines() if line.strip()]
    description = '\n'.join('- ' + line for line in lines) or '- Новая версия биндера уже доступна.'
    if len(description) > 2800:
        description = description[:2750].rstrip() + '...\nПолное описание на GitHub.'
    asset = download_asset(release)
    download = asset['browser_download_url'] if asset else release['html_url']
    title = 'Скачать .ahk' if asset and asset['name'].endswith('.ahk') else 'Скачать'
    links = f"**[{title}]({download})** · [Релиз на GitHub]({release['html_url']}) · [Поддержка]({SUPPORT})"
    parts = [
        {'type': 12, 'items': [{'media': {'url': 'attachment://banner.png'}, 'description': 'Binder by Hatiksu ' + version}]},
        {'type': 10, 'content': '### Что изменилось\n' + description},
        {'type': 10, 'content': links}
    ]
    if release.get('published_at'):
        date = datetime.fromisoformat(release['published_at'].replace('Z', '+00:00')).astimezone(timezone(timedelta(hours=3)))
        months = 'января февраля марта апреля мая июня июля августа сентября октября ноября декабря'.split()
        parts.append({'type': 10, 'content': f'-# {date.day} {months[date.month-1]} {date.year} г. • {date:%H:%M} МСК'})
    return {'username': 'Binder by Hatiksu', 'allowed_mentions': {'parse': []}, 'flags': 32768,
            'avatar_url': 'https://raw.githubusercontent.com/hatiksu/ahk_binder/main/assets/Binder.png',
            'attachments': [{'id': 0, 'filename': 'banner.png'}],
            'components': [{'type': 17, 'accent_color': 0x9260FA, 'components': parts}]}


def get_release(repository, tag, token):
    url = f"https://api.github.com/repos/{repository}/releases/tags/{quote(tag, safe='')}"
    headers = {'Accept': 'application/vnd.github+json', 'User-Agent': 'Binder-by-Hatiksu'}
    if token:
        headers['Authorization'] = 'Bearer ' + token
    with urlopen(Request(url, headers=headers), timeout=20) as response:
        return json.load(response)

def send(webhook, message, image):
    parsed = urlparse(webhook)
    if parsed.scheme != 'https' or parsed.hostname != 'discord.com' or (not re.fullmatch('/api(?:/v\\d+)?/webhooks/\\d+/[A-Za-z0-9_-]+', parsed.path)):
        raise ValueError('РќРµРєРѕСЂСЂРµРєС‚РЅС‹Р№ Р°РґСЂРµСЃ Discord webhook')
    query = dict(parse_qsl(parsed.query))
    query['with_components'] = 'true'
    query['wait'] = 'true'
    url = urlunparse(parsed._replace(query=urlencode(query)))
    boundary = uuid.uuid4().hex
    data = (f'--{boundary}\r\nContent-Disposition: form-data; name="payload_json"\r\n'
            'Content-Type: application/json\r\n\r\n' + json.dumps(message, ensure_ascii=False) +
            f'\r\n--{boundary}\r\nContent-Disposition: form-data; name="files[0]"; filename="banner.png"\r\n'
            'Content-Type: image/png\r\n\r\n').encode() + image + f'\r\n--{boundary}--\r\n'.encode()
    request = Request(url, data=data, headers={'Content-Type': 'multipart/form-data; boundary=' + boundary,
                                             'User-Agent': 'Binder-by-Hatiksu'}, method='POST')
    with urlopen(request, timeout=25) as response:
        result = json.load(response)
        print('РђРЅРѕРЅСЃ РѕРїСѓР±Р»РёРєРѕРІР°РЅ. РЎРѕРѕР±С‰РµРЅРёРµ: ' + result['id'])

def main():
    if len(sys.argv) == 3 and sys.argv[1] == '--preview':
        print(json.dumps(payload(json.loads(Path(sys.argv[2]).read_text(encoding='utf-8'))), ensure_ascii=False, indent=2))
        return
    webhook = os.environ.get('DISCORD_WEBHOOK_URL', '')
    if not webhook:
        raise ValueError('Р”РѕР±Р°РІСЊС‚Рµ secret DISCORD_RELEASE_WEBHOOK РІ РЅР°СЃС‚СЂРѕР№РєР°С… Actions СЂРµРїРѕР·РёС‚РѕСЂРёСЏ')
    repository = os.environ['GITHUB_REPOSITORY']
    tag = os.environ['RELEASE_TAG']
    for attempt in range(25):
        release = get_release(repository, tag, os.environ.get('GH_TOKEN', ''))
        if release.get('draft') or release.get('prerelease'):
            print('Р§РµСЂРЅРѕРІРёРєРё Рё РїСЂРµРґРІР°СЂРёС‚РµР»СЊРЅС‹Рµ РІРµСЂСЃРёРё РЅРµ РїСѓР±Р»РёРєСѓСЋС‚СЃСЏ.')
            return
        if download_asset(release):
            send(webhook, payload(release), banner(tag.removeprefix('v')))
            return
        if attempt < 24:
            time.sleep(5)
    raise ValueError('Р¤Р°Р№Р» СЂРµР»РёР·Р° РµС‰С‘ РЅРµ Р·Р°РіСЂСѓР¶РµРЅ. Р—Р°РїСѓСЃС‚РёС‚Рµ workflow РїРѕСЃР»Рµ Р·Р°РіСЂСѓР·РєРё Р±РёРЅРґРµСЂР°')
if __name__ == '__main__':
    try:
        main()
    except HTTPError as error:
        print(f'РЎРµСЂРІРёСЃ РІРµСЂРЅСѓР» HTTP {error.code}.', file=sys.stderr)
        sys.exit(1)
    except URLError:
        print('РќРµ СѓРґР°Р»РѕСЃСЊ СЃРѕРµРґРёРЅРёС‚СЊСЃСЏ СЃ СЃРµСЂРІРёСЃРѕРј. РђРґСЂРµСЃ РІРµР±С…СѓРєР° СЃРєСЂС‹С‚.', file=sys.stderr)
        sys.exit(1)
    except (ValueError, KeyError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
