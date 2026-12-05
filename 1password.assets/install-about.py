#!/usr/bin/env python3
# platform: host-agnostic
"""Add the optional About action to a compatible 1Password Electron bundle."""

import hashlib
import json
import os
from pathlib import Path
import stat
import struct
import sys
import tempfile


MARKER = b'/* porthole-1password-about:1 */'
BOOTSTRAP = b'''
try {
  require('/usr/local/share/porthole/preset-assets/porthole-about.cjs')
    .install(require('electron').app);
} catch {}
'''


def install(archive):
    original = archive.read_bytes()
    prefix, header_size, payload_size, json_size = struct.unpack_from('<4I', original)
    data_offset = 8 + header_size
    if (prefix != 4 or payload_size + 4 != header_size
            or not 16 + json_size <= data_offset <= len(original)):
        return False
    header = json.loads(original[16:16 + json_size])
    files = header['files']

    def read(entry):
        offset = data_offset + int(entry['offset'])
        end = offset + entry['size']
        if not data_offset <= offset <= end <= len(original):
            raise ValueError('Invalid ASAR entry')
        return original[offset:end]

    package = json.loads(read(files['package.json']))
    if package.get('name') != '@1password/oph' or package.get('main') not in ('main.js', './main.js'):
        return False
    main = files['main.js']
    source = read(main)
    if MARKER in source:
        return True
    if b'.on("open-url"' not in source or b'.urlService.captureUrl(' not in source:
        return False

    changed = source + b'\n' + MARKER + BOOTSTRAP
    integrity = main.get('integrity')
    if integrity:
        block_size = integrity['blockSize']
        if integrity['algorithm'] != 'SHA256' or block_size <= 0:
            return False
        integrity['hash'] = hashlib.sha256(changed).hexdigest()
        integrity['blocks'] = [
            hashlib.sha256(changed[start:start + block_size]).hexdigest()
            for start in range(0, len(changed), block_size)
        ]
    main.update(offset=str(len(original) - data_offset), size=len(changed))
    encoded = json.dumps(header, separators=(',', ':'), ensure_ascii=False).encode()
    padding = b'\0' * (-len(encoded) % 4)
    aligned = len(encoded) + len(padding)
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(dir=archive.parent, delete=False) as output:
            temporary = Path(output.name)
            output.write(struct.pack('<4I', 4, 8 + aligned, 4 + aligned, len(encoded)))
            output.write(encoded)
            output.write(padding)
            output.write(memoryview(original)[data_offset:])
            output.write(changed)
        temporary.chmod(stat.S_IMODE(archive.stat().st_mode))
        os.replace(temporary, archive)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)
    return True


if __name__ == '__main__':
    try:
        enabled = install(Path(sys.argv[1]))
    except (OSError, ValueError, KeyError, TypeError, struct.error):
        enabled = False
    print('1Password About: live action available' if enabled else
          '1Password About: using the launcher fallback')
