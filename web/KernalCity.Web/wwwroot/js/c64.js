// c64.js - browser glue between the page of Kernal City and the Tedd.Commodore C64 emulator.
//
// This ES module is imported from C# with JSHost.ImportAsync("c64", <url>) and bound through the
// [JSImport] declarations in Interop/C64Js.cs. It is deliberately framework-free so any web host
// (Blazor, a plain .NET WebAssembly browser app, ...) can reuse it. Responsibilities:
//
//   video  : attachCanvas / presentFrame   - one RGBA frame (384x272) per call, drawn with putImageData
//   audio  : audioStart / audioWrite / ... - AudioWorklet fed with 16-bit PCM chunks (see c64-audio-worklet.js)
//   input  : attachInput / detachInput     - keyboard events on the document while the screen has focus
//   loop   : startLoop / stopLoop          - requestAnimationFrame calling the [JSExport] BrowserLoop.Tick
//   misc   : attachGestures               - sound and full screen at the first user gesture
//
// Byte buffers arrive as MemoryView objects (a view over the WebAssembly heap that is only valid during the
// call); slice() copies them out.

let canvas = null;
let ctx = null;
let imageData = null;
let imageBytes = null;   // Uint8Array view over imageData's buffer (MemoryView.copyTo needs a Uint8Array)

let audioCtx = null;
let workletNode = null;

let loopHandle = 0;
let tickFn = null;
let inputHandlers = null;

const runtimeVersion = "1.0";
const MIN_KEY_MS = 130;

// ---------------------------------------------------------------- video

export function attachCanvas(canvasId, width, height) {
    canvas = document.getElementById(canvasId);
    if (!canvas) throw new Error("canvas '" + canvasId + "' not found");
    canvas.width = width;
    canvas.height = height;
    ctx = canvas.getContext("2d", { alpha: false, desynchronized: true });
    const pixels = new Uint8ClampedArray(width * height * 4);
    imageData = new ImageData(pixels, width, height);
    imageBytes = new Uint8Array(pixels.buffer);
    ctx.fillStyle = "#000";
    ctx.fillRect(0, 0, width, height);
}

export function presentFrame(rgba) {
    if (!ctx) return;
    // MemoryView.copyTo is the cheapest path: one copy from the WebAssembly heap straight into the ImageData's
    // buffer (through a Uint8Array view of it, which is what copyTo accepts). Fall back to slice()+set().
    if (typeof rgba.copyTo === "function") rgba.copyTo(imageBytes);
    else imageData.data.set(rgba.slice());
    ctx.putImageData(imageData, 0, 0);
}

// ---------------------------------------------------------------- audio

export async function audioStart() {
    if (!audioCtx) {
        const Ctor = window.AudioContext || window.webkitAudioContext;
        audioCtx = new Ctor({ latencyHint: "interactive" });
        await audioCtx.audioWorklet.addModule(new URL("./c64-audio-worklet.js", import.meta.url));
        workletNode = new AudioWorkletNode(audioCtx, "c64-pcm", {
            numberOfInputs: 0,
            numberOfOutputs: 1,
            outputChannelCount: [1],
            processorOptions: { sampleRate: audioCtx.sampleRate }
        });
        workletNode.connect(audioCtx.destination);
    }
    // A browser keeps the context suspended until a user gesture. Do not wait: attachGestures resumes it.
    ensureAudioRunning();
    return audioCtx.sampleRate;
}

// resume() only succeeds inside a user gesture and its promise may stay pending without one, so never wait
// for it longer than a moment; the emulator runs regardless and the next key/pointer gesture retries.
async function ensureAudioRunning() {
    if (!audioCtx || audioCtx.state === "running") return;
    try {
        await Promise.race([audioCtx.resume(), new Promise(r => setTimeout(r, 1500))]);
    } catch (e) {
        console.warn("AudioContext.resume failed", e);
    }
}

export function audioState() {
    return audioCtx ? audioCtx.state : "none";
}

// pcm16: MemoryView over little-endian signed 16-bit mono samples
export function audioWrite(pcm16) {
    if (!workletNode) return;
    const bytes = pcm16.slice();
    workletNode.port.postMessage({ t: "pcm", buf: bytes.buffer }, [bytes.buffer]);
}

export function audioClear() {
    if (workletNode) workletNode.port.postMessage({ t: "clear" });
}

export async function audioSuspend() {
    if (audioCtx && audioCtx.state === "running") await audioCtx.suspend();
}

export async function audioResume() {
    if (audioCtx && audioCtx.state !== "running") await audioCtx.resume();
}

// ---------------------------------------------------------------- input

// onKey(code, isDown) returns true when the key is bound (the event is then swallowed);
// onBlur() is raised when the focus element loses focus or the window blurs (release everything).
export function attachInput(focusElementId, onKey, onBlur) {
    detachInput();
    const el = document.getElementById(focusElementId);
    if (!el) throw new Error("element '" + focusElementId + "' not found");
    const hasFocus = () => document.activeElement === el || el.contains(document.activeElement);
    // A game frame is longer than a short tap of a key (about 55 ms at 18 frames per second). Thus a key stays
    // down for a minimum time, or the game does not see the tap.
    const downAt = new Map();      // code -> time of the keydown
    const pending = new Map();     // code -> timer of a delayed release
    const keydown = e => {
        if (!hasFocus()) return;
        ensureAudioRunning();          // a key press is a user gesture: good moment to unblock audio
        if (e.repeat) { e.preventDefault(); return; }
        const timer = pending.get(e.code);
        if (timer) { clearTimeout(timer); pending.delete(e.code); }
        downAt.set(e.code, performance.now());
        if (onKey(e.code, true)) e.preventDefault();
    };
    const keyup = e => {
        if (!hasFocus()) return;
        const held = performance.now() - (downAt.get(e.code) ?? 0);
        if (held < MIN_KEY_MS) {
            e.preventDefault();
            const code = e.code;
            pending.set(code, setTimeout(() => { pending.delete(code); onKey(code, false); }, MIN_KEY_MS - held));
            return;
        }
        if (onKey(e.code, false)) e.preventDefault();
    };
    const blur = () => {
        for (const timer of pending.values()) clearTimeout(timer);
        pending.clear();
        onBlur();
    };
    const pointerdown = () => ensureAudioRunning();
    document.addEventListener("keydown", keydown);
    document.addEventListener("keyup", keyup);
    el.addEventListener("blur", blur);
    el.addEventListener("pointerdown", pointerdown);
    window.addEventListener("blur", blur);
    inputHandlers = { el, keydown, keyup, blur, pointerdown };
}

export function detachInput() {
    if (!inputHandlers) return;
    document.removeEventListener("keydown", inputHandlers.keydown);
    document.removeEventListener("keyup", inputHandlers.keyup);
    inputHandlers.el.removeEventListener("blur", inputHandlers.blur);
    inputHandlers.el.removeEventListener("pointerdown", inputHandlers.pointerdown);
    window.removeEventListener("blur", inputHandlers.blur);
    inputHandlers = null;
}

export function focusElement(id) {
    const el = document.getElementById(id);
    if (el) el.focus({ preventScroll: true });
}

// ---------------------------------------------------------------- frame loop

// Resolves the [JSExport] Tick method of the .NET side. The Blazor runtime exposes getDotnetRuntime(0);
// a fallback callback can be supplied by the host for other runtimes.
async function resolveTick(fallback) {
    try {
        if (typeof globalThis.getDotnetRuntime === "function") {
            const runtime = await globalThis.getDotnetRuntime(0);
            const exports = await runtime.getAssemblyExports("KernalCity.Web");
            const fn = exports?.KernalCity?.Web?.Interop?.BrowserLoop?.Tick;
            if (typeof fn === "function") return fn;
        }
    } catch (e) {
        console.warn("getAssemblyExports failed, using callback", e);
    }
    return fallback;
}

export async function startLoop(fallbackTick) {
    if (loopHandle) return;
    tickFn = await resolveTick(fallbackTick);
    if (!tickFn) throw new Error("no tick function available");
    const step = t => {
        loopHandle = requestAnimationFrame(step);
        try { tickFn(t); }
        catch (e) { console.error("emulator tick failed", e); stopLoop(); }
    };
    loopHandle = requestAnimationFrame(step);
}

export function stopLoop() {
    if (loopHandle) cancelAnimationFrame(loopHandle);
    loopHandle = 0;
}

export function now() {
    return performance.now();
}

// ---------------------------------------------------------------- gestures

// A browser permits sound and full screen only as the result of a user gesture. Thus the first key, click or
// touch does the two. After that: the key F or the button changes between full screen and window.
function toggleFullscreen(el, onlyEnter) {
    const current = document.fullscreenElement || document.webkitFullscreenElement;
    if (current) {
        if (onlyEnter) return;
        if (document.exitFullscreen) document.exitFullscreen();
        else if (document.webkitExitFullscreen) document.webkitExitFullscreen();
        return;
    }
    try {
        const p = el.requestFullscreen ? el.requestFullscreen({ navigationUI: "hide" })
            : el.webkitRequestFullscreen ? el.webkitRequestFullscreen() : null;
        if (p && p.catch) p.catch(() => { /* refused: the page stays in the window */ });
    } catch { /* not available */ }
}

export function attachGestures(stageId, buttonId) {
    const el = document.getElementById(stageId);
    if (!el) return;
    // Full screen is requested at each gesture until the browser accepts it one time. After that only the key F
    // and the button change it, thus a person who leaves full screen (Esc) stays in the window.
    let entered = false;
    const onChange = () => { if (document.fullscreenElement || document.webkitFullscreenElement) entered = true; };
    document.addEventListener("fullscreenchange", onChange);
    document.addEventListener("webkitfullscreenchange", onChange);
    const gesture = () => {
        ensureAudioRunning();
        el.focus({ preventScroll: true });
        if (!entered) toggleFullscreen(el, true);
    };
    document.addEventListener("keydown", e => {
        if (e.repeat || e.code === "Escape" || e.code === "F11") return;
        if (e.code === "KeyF" && entered) { toggleFullscreen(el, false); return; }
        gesture();
    });
    // A touch permits full screen at its end (pointerup / click), a mouse also at pointerdown.
    document.addEventListener("pointerdown", e => { if (e.pointerType === "mouse") gesture(); else ensureAudioRunning(); });
    document.addEventListener("pointerup", e => { if (e.pointerType !== "mouse") gesture(); });
    const button = document.getElementById(buttonId);
    if (button) {
        for (const type of ["pointerdown", "pointerup"]) button.addEventListener(type, e => e.stopPropagation());
        button.addEventListener("click", () => { entered = true; ensureAudioRunning(); toggleFullscreen(el, false); el.focus({ preventScroll: true }); });
    }
    el.addEventListener("contextmenu", e => e.preventDefault());
}
