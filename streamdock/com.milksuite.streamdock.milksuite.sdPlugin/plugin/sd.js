// The connection to VSD Craft / Stream Dock: it starts this program with
//   -port <n> -pluginUUID <id> -registerEvent <event> -info <json>
// and both sides exchange JSON events over ws://127.0.0.1:<port>.
const WebSocket = require('ws');

function args(argv) {
    const a = {};
    for (let i = 2; i + 1 < argv.length; i += 2) a[argv[i].replace(/^-+/, '')] = argv[i + 1];
    return a;
}

function connect(onEvent) {
    const a = args(process.argv);
    const ws = new WebSocket('ws://127.0.0.1:' + a.port);
    ws.on('open', () => ws.send(JSON.stringify({ event: a.registerEvent, uuid: a.pluginUUID })));
    ws.on('close', () => process.exit(0));
    ws.on('error', () => {});
    ws.on('message', data => {
        let m;
        try { m = JSON.parse(data.toString()); } catch { return; }
        try { onEvent(m); } catch (e) { console.error(e); }
    });
    const send = m => { if (ws.readyState === WebSocket.OPEN) ws.send(JSON.stringify(m)); };
    return {
        setImage: (context, image) => send({ event: 'setImage', context, payload: { target: 0, image } }),
        toPanel: (action, context, payload) => send({ event: 'sendToPropertyInspector', action, context, payload }),
    };
}

module.exports = { connect };
