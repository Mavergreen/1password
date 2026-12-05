'use strict';

const assert = require('node:assert/strict');
const {once, EventEmitter} = require('node:events');
const fs = require('node:fs/promises');
const net = require('node:net');
const os = require('node:os');
const path = require('node:path');
const {createInterface} = require('node:readline');
const {install} = require('../1password.assets/porthole-about.cjs');

async function test() {
  const directory = await fs.mkdtemp(path.join(os.tmpdir(), 'porthole-about-'));
  const socket = path.join(directory, 'menu.sock');
  const app = new EventEmitter();
  const opened = [];
  const vendor = {
    urlService: {captureUrl(url) { opened.push(url); }},
  };
  const handler = (_event, url) => vendor.urlService.captureUrl(url);
  const bridge = install(app, socket);
  try {
    app.on('open-url', () => {});
    await new Promise(resolve => setImmediate(resolve));
    await assert.rejects(fs.stat(socket), {code: 'ENOENT'});
    app.on('open-url', handler);
    await once(bridge, 'listening', {signal: AbortSignal.timeout(5000)});
    assert.equal((await fs.stat(socket)).mode & 0o777, 0o600);
    const client = net.createConnection(socket);
    const lines = createInterface(client);
    try {
      client.write('{"t":"action","action":"about"}\n{"t":"hello","v":1}\n');
      const [advertised] = await once(lines, 'line', {signal: AbortSignal.timeout(5000)});
      assert.deepEqual(JSON.parse(advertised), {t: 'actions', actions: ['about']});
      assert.deepEqual(opened, []);
      client.write('{"t":"action","action":"open","url":"onepassword://ignored"}\n');
      client.write('{"t":"action","action":"about","url":"onepassword://ignored"}\n');
      client.write('{"t":"hello","v":1}\n');
      await once(lines, 'line', {signal: AbortSignal.timeout(5000)});
      assert.deepEqual(opened, ['onepassword://settings/about']);
    } finally {
      lines.close();
      client.destroy();
    }
  } finally {
    app.emit('will-quit');
    await fs.rm(directory, {recursive: true, force: true});
  }
}

test().then(() => console.log('PASS About uses only the running vendor handler'), error => {
  console.error(error);
  process.exitCode = 1;
});
