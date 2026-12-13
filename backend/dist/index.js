import path from 'node:path';
import { createVeriVoiceApp } from './app.js';
import { config } from './config.js';
const dbPath = path.resolve(process.cwd(), 'data', 'verivoice-db.json');
const { server } = createVeriVoiceApp(dbPath);
server.listen(config.port, () => {
    console.log(`VeriVoice Agent Backend listening on http://localhost:${config.port}`);
    console.log(`WebSocket Voice Stream ready at ws://localhost:${config.port}/ws/voice`);
    console.log(`WebSocket Assisted Gemini Live Stream ready at ws://localhost:${config.port}/ws/live`);
});
