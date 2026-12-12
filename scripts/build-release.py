"""Build the public release assets from a committed Git tree. Python 3 + Git only."""
import argparse
import hashlib
from pathlib import Path
import re
import subprocess
import zipfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--output', type=Path, required=True, help='Directory for release assets')
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
commit = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip()
recipe = subprocess.check_output(['git', 'show', commit + ':recipe/jrscore.yaml'], cwd=root, text=True)
version = re.search(r"^version:\s*['\"]?([0-9.]+)", recipe, re.M).group(1)
assert '/releases/download/v' + version + '/jrscore.zip' in recipe, 'Recipe version and download disagree'
output = args.output.resolve()
output.mkdir(parents=True, exist_ok=True)
archive = output / 'jrscore.zip'
subprocess.run(['git', 'archive', '--format=zip', '--prefix=jrscore/', '--output=' + str(archive), commit], cwd=root, check=True)
with zipfile.ZipFile(archive) as pack:
    assert pack.testzip() is None
    names = pack.namelist()
    assert all(n.startswith('jrscore/') and '/.git/' not in n and '..' not in Path(n).parts for n in names)
    assert 'jrscore/resources/[CORE]/jrs_core/fxmanifest.lua' in names
    assert 'jrscore/sql/jrscore.sql' in names
digest = hashlib.file_digest(archive.open('rb'), 'sha256').hexdigest()
(output / 'SHA256SUMS.txt').write_text(digest + '  jrscore.zip\n', encoding='ascii')
print(f'Built JRS Core v{version} from {commit}: {archive.stat().st_size} bytes')
print(f'SHA-256: {digest}')
