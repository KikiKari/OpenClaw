// abstraction-provenance: {"artifact_sha256": "6ecc44ae0db2ed798d287c58e101f494dda4e2e5a6de93d90904908cf8652319", "source_sha256": "c1cad80bd37ab3573619a1ac7fe4744aa465fa0c9ec83918fb9b2e57265d7031", "target_language": "javascript"}
// screen.py — portiert nach javascript
// Quelle: python, Manager: screen.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const { Console } = require("console-screen");

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

(async () => {
  const console = new Console({ style: "bold white on red" });

  await console.screen(async () => {
    const text = "[blink]Don't Panic![/blink]";
    console.update({ text });
    await sleep(5000);
  });
})();
