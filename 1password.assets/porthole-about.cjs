'use strict';

const fs = require('node:fs');
const net = require('node:net');
const path = require('node:path');
const ABOUT_URL = 'onepassword://settings/about';

function install(app, socketPath = '/run/user/1000/porthole-menu.sock') {
  const uid = process.getuid();
  const directory = fs.statSync(path.dirname(socketPath));
  if (!directory.isDirectory() || directory.uid !== uid || (directory.mode & 0o077)) return;

  let handler;
  let stopped = false;
  let client;
  const server = net.createServer(connection => {
    if (client) { connection.destroy(); return; }
    client = connection;
    let ready = false;
    let buffer = '';
    connection.setEncoding('utf8');
    connection.on('data', chunk => {
      buffer += chunk;
      if (buffer.length > 16384) { connection.destroy(); return; }
      let end;
      while ((end = buffer.indexOf('\n')) >= 0) {
        const line = buffer.slice(0, end);
        buffer = buffer.slice(end + 1);
        try {
          const message = JSON.parse(line);
          if (message?.t === 'hello' && message.v === 1) {
            ready = true;
            connection.write('{"t":"actions","actions":["about"]}\n');
          } else if (ready && message?.t === 'action' && message.action === 'about') {
            handler.call(app, {preventDefault() {}}, ABOUT_URL);
          }
        } catch {}
      }
    });
    connection.on('error', () => connection.destroy());
    connection.on('close', () => { if (client === connection) client = undefined; });
  });
  server.on('error', () => {});
  server.on('listening', () => {
    try { fs.chmodSync(socketPath, 0o600); } catch { server.close(); }
    server.unref();
  });

  function listen() {
    if (stopped) return;
    let existing;
    try { existing = fs.lstatSync(socketPath); }
    catch (error) { if (error.code === 'ENOENT') server.listen(socketPath); return; }
    if (!existing.isSocket() || existing.uid !== uid) return;
    const probe = net.createConnection(socketPath);
    probe.on('connect', () => probe.destroy());
    probe.on('error', error => {
      if (stopped || error.code !== 'ECONNREFUSED') return;
      try {
        const current = fs.lstatSync(socketPath);
        if (current.ino !== existing.ino || current.dev !== existing.dev) return;
        fs.unlinkSync(socketPath);
        server.listen(socketPath);
      } catch {}
    });
  }

  function findHandler() {
    if (stopped || handler) return;
    handler = app.listeners('open-url').find(listener =>
      Function.prototype.toString.call(listener).includes('.urlService.captureUrl('));
    if (!handler) return;
    app.removeListener('newListener', observe);
    listen();
  }
  function observe(event) {
    if (event === 'open-url') setImmediate(findHandler);
  }

  app.on('newListener', observe);
  app.once('will-quit', () => {
    stopped = true;
    app.removeListener('newListener', observe);
    client?.destroy();
    if (server.listening) server.close();
  });
  findHandler();
  return server;
}

module.exports = {install};
