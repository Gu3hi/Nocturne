"""Read-only local IPA checks for paired development and ad hoc installs on macOS."""
import argparse
import datetime
import fnmatch
import json
import plistlib
from pathlib import Path
import subprocess
import tempfile
import zipfile


def command(*args):
    return subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=20)


def device_ids():
    with tempfile.TemporaryDirectory() as work:
        output = Path(work) / 'devices.json'
        result = command('xcrun', 'devicectl', 'list', 'devices', '-j', output, '--timeout', '8')
        if result.returncode != 0 or not output.exists():
            return {}
        devices = {}
        for d in json.loads(output.read_bytes())['result']['devices']:
            h = d['hardwareProperties']
            if h.get('udid'):
                devices.setdefault(h['platform'],set()).add(h['udid'].upper())
        return {k:v.pop() for k,v in devices.items() if len(v)==1}


def check(archive, ids, strict=True):
    failures = []
    teams = set()
    phone_profile = None
    with tempfile.TemporaryDirectory() as work, zipfile.ZipFile(archive) as zip_file:
        # Never execute the app, follow symlinks or enumerate the user's signing keys.
        manifests = [n for n in zip_file.namelist() if n.startswith('Payload/') and n.endswith('.app/Info.plist')]
        main = [n for n in manifests if n.count('/')==2]
        if len(main)!=1:
            raise ValueError('未找到唯一的主程序 Info.plist')
        watch = [n for n in manifests if n.startswith(main[0][:-10]+'Watch/') and n.count('/')==4]
        if len(watch)!=1:
            raise ValueError('没有找到 Watch 子包，或子包数量不符')
        if sum(i.file_size for i in zip_file.infolist()) > 300*1024*1024:
            raise ValueError('文件大小超过眠屿检查范围')
        zip_file.extractall(work)
        phone = plistlib.loads(zip_file.read(main[0]))
        base = phone['CFBundleIdentifier']
        for platform, manifest in [('iOS',main[0]),('watchOS',watch[0])]:
            bundle = Path(work,manifest).parent
            info = plistlib.loads(zip_file.read(manifest))
            bid = info['CFBundleIdentifier']
            print(platform, bid, '最低版本',info.get('MinimumOSVersion','未知'))
            if platform=='watchOS':
                if info.get('WKCompanionAppBundleIdentifier')!=base:
                    failures.append('手表的 WKCompanionAppBundleIdentifier 与手机包名不一致')
                if bid!=base+'.watchkitapp':
                    failures.append('手表标识没有使用手机包名加 .watchkitapp')
                if any(info.get(k)!=phone.get(k) for k in ('CFBundleVersion','CFBundleShortVersionString')):
                    failures.append('手机与手表版本不一致')
                if not info.get('WKApplication') or 'WatchOS' not in info.get('CFBundleSupportedPlatforms',[]):
                    failures.append('缺少 watchOS 真机应用标记')
            if not (bundle/info['CFBundleExecutable']).is_file():
                failures.append(platform+' 可执行文件缺失')
            if not strict:
                continue
            verified = command('codesign','--verify','--strict',bundle)
            if verified.returncode:
                reason = verified.stderr.decode(errors='replace').strip().splitlines()[0].split(': ',1)[-1]
                failures.append(platform+' 签名校验未通过，'+reason)
            raw = command('codesign','-d','--entitlements','-','--xml',bundle).stdout
            entitlements = plistlib.loads(raw) if raw else None
            if not entitlements:
                failures.append(platform+' 未能读取有效的签名权限，无法确认实际生效的权限')
            profile = bundle/'embedded.mobileprovision'
            if not profile.is_file():
                failures.append(platform+' 无内嵌开发或 Ad Hoc 描述文件')
                continue
            if platform == 'iOS':
                phone_profile = profile.read_bytes()
            elif profile.read_bytes() == phone_profile:
                print('手机与手表内嵌了完全相同的描述文件')
            decoded = command('security','cms','-D','-i',profile)
            if decoded.returncode or not decoded.stdout:
                failures.append(platform+' 无法解析描述文件')
                continue
            provision = plistlib.loads(decoded.stdout)
            allowed = provision.get('Entitlements',{})
            exp = provision.get('ExpirationDate')
            if exp and exp.replace(tzinfo=datetime.timezone.utc) <= datetime.datetime.now(datetime.timezone.utc):
                failures.append(platform+' 描述文件已过期')
            pattern = allowed.get('application-identifier','')
            appids = [prefix+'.'+bid for prefix in provision.get('ApplicationIdentifierPrefix',[])]
            if not any(fnmatch.fnmatchcase(appid,pattern) for appid in appids):
                failures.append(platform+' 描述文件的 App ID 不匹配包名 '+bid)
            if entitlements:
                team = entitlements.get('com.apple.developer.team-identifier')
                if team:
                    teams.add(team)
                if not team or team not in provision.get('TeamIdentifier',[]):
                    failures.append(platform+' 团队标识不匹配')
                appid = entitlements.get('application-identifier','')
                if appid not in appids or not fnmatch.fnmatchcase(appid,pattern):
                    failures.append(platform+' 签名中的应用 ID 与包名或描述文件不匹配')
            devices = {v.upper() for v in provision.get('ProvisionedDevices',[])}
            if not provision.get('ProvisionsAllDevices'):
                print(platform, '描述文件登记设备数',len(devices))
                if not devices:
                    failures.append(platform+' 描述文件未列出可直接安装的设备')
                elif platform not in ids:
                    print(platform,'本机没有唯一对应设备，未比对 UDID')
                elif ids[platform] not in devices:
                    failures.append(platform+' 描述文件未包含本机记录的设备 UDID')
                else:
                    print(platform,'设备 UDID 匹配')
            capabilities = ['com.apple.developer.healthkit']
            if platform=='watchOS':
                capabilities.append('com.apple.developer.healthkit.background-delivery')
            for key in capabilities:
                if not allowed.get(key):
                    failures.append(platform+' 描述文件缺少功能授权 '+key)
                elif entitlements and not entitlements.get(key):
                    failures.append(platform+' 应用签名缺少功能授权 '+key)
    if len(teams)>1:
        failures.append('手机和手表签名团队不同')
    for issue in failures:
        print('检查项未通过', issue)
    if not failures:
        print('所检查项目通过，仅为静态检查，未执行安装')
    return int(bool(failures))


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('ipa',type=Path)
    parser.add_argument('--structure-only',action='store_true')
    args = parser.parse_args()
    try:
        raise SystemExit(check(args.ipa, {} if args.structure_only else device_ids(), not args.structure_only))
    except (ValueError,KeyError,OSError,zipfile.BadZipFile,plistlib.InvalidFileException,subprocess.TimeoutExpired) as error:
        raise SystemExit('检查失败 '+str(error))
