# platform: host-agnostic
import hashlib
import importlib.util
import json
from pathlib import Path
import struct
import tempfile

root = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('about', root / '1password.assets/install-about.py')
about = importlib.util.module_from_spec(spec)
spec.loader.exec_module(about)


def archive_with(main):
    package = b'{"name":"@1password/oph","main":"./main.js"}'
    header = {'files': {
        'package.json': {'offset': '0', 'size': len(package)},
        'main.js': {'offset': str(len(package)), 'size': len(main), 'integrity': {
            'algorithm': 'SHA256', 'blockSize': 128,
            'hash': hashlib.sha256(main).hexdigest(),
            'blocks': [hashlib.sha256(main).hexdigest()],
        }},
        'other': {'offset': str(len(package) + len(main)), 'size': 6},
    }}
    encoded = json.dumps(header).encode()
    padding = b'\0' * (-len(encoded) % 4)
    aligned = len(encoded) + len(padding)
    return (struct.pack('<4I', 4, aligned + 8, aligned + 4, len(encoded))
            + encoded + padding + package + main + b'intact')


with tempfile.TemporaryDirectory() as temporary:
    archive = Path(temporary) / 'app.asar'
    original = archive_with(b'console.log("changed vendor handler")')
    archive.write_bytes(original)
    assert not about.install(archive)
    assert archive.read_bytes() == original
    vendor = b'app.on("open-url", ((event, url) => this.urlService.captureUrl(url)));'
    archive.write_bytes(archive_with(vendor))
    assert about.install(archive)
    installed = archive.read_bytes()
    assert about.install(archive)
    assert archive.read_bytes() == installed
    _, header_size, _, json_size = struct.unpack_from('<4I', installed)
    data = installed[8 + header_size:]
    files = json.loads(installed[16:16 + json_size])['files']
    main = files['main.js']
    changed = data[int(main['offset']):][:main['size']]
    assert changed.startswith(vendor)
    assert about.MARKER in changed
    assert main['integrity']['hash'] == hashlib.sha256(changed).hexdigest()
    assert data[int(files['other']['offset']):][:6] == b'intact'
print('PASS the archive patch is additive, idempotent and leaves unsupported bundles intact')
