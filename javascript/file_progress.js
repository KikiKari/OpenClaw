// abstraction-provenance: {"artifact_sha256": "733043fc05706c806a07f3d94cf376aec2fea2a0d9393ba1e73a0eb469e40d83", "source_sha256": "4092e8512dee9ded5fd399548b3c977adf008bdf87360b4dfb04a50a34f12cfd", "target_language": "javascript"}
// file_progress.py — portiert nach javascript
// Quelle: python, Manager: file_progress.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

import { sleep } from 'node:timers/promises';

const url = 'https://www.textualize.io';

const response = await fetch(url);
const size = Number(response.headers.get('content-length'));

const lines = [];
for await (const chunk of response.body.getReader()) {
  lines.push(chunk.toString('utf8'));
  await sleep(0.1);
}

const text = lines.join('');
const total = text.length;
const chunkSize = Math.max(1, Math.floor(total / 40));

for (let i = 0; i < text.length; i += chunkSize) {
  const slice = text.slice(i, i + chunkSize);
  process.stdout.write(slice);
  const progress = (i + chunkSize) / total;
  const barWidth = 40;
  const filled = Math.round(barWidth * progress);
  process.stdout.write(`\r[${'█'.repeat(filled)}${'░'.repeat(barWidth - filled)}] ${Math.round(progress * 100)}%`);
  await sleep(0.1);
}

process.stdout.write('\n');
