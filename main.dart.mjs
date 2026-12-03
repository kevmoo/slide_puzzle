// Compiles a dart2wasm-generated main module from `source` which can then
// be instantiated via the `instantiate` method.
//
// `source` needs to be a `Response` object (or promise thereof) e.g. created
// via the `fetch()` JS API.
export async function compileStreaming(source) {
  const builtins = {builtins: ['js-string'], importedStringConstants: ''};
  return new CompiledApp(
      await _compileStreaming(source, builtins), builtins);
}

// Compiles a dart2wasm-generated wasm module from `bytes` which is then
// instantiable via the `instantiate` method.
export async function compile(bytes) {
  const builtins = {builtins: ['js-string'], importedStringConstants: ''};
  return new CompiledApp(await WebAssembly.compile(bytes, builtins), builtins);
}

let _isCompileStreamingSupported;
async function _compileStreaming(source, builtins) {
  _isCompileStreamingSupported ??= WebAssembly.compileStreaming(
    new Response(
      new Uint8Array([0,97,115,109,1,0,0,0,1,4,1,96,0,0,2,23,1,14,119,97,115,109,58,106,115,45,115,116,114,105,110,103,4,99,97,115,116,0,0]),
      {headers: {'Content-Type': 'application/wasm'}},
    ),
    builtins,
  ).then(() => false, (e) => e instanceof WebAssembly.CompileError);
  if (await _isCompileStreamingSupported) {
    return WebAssembly.compileStreaming(source, builtins);
  }
  return WebAssembly.compile(await (await source).arrayBuffer(), builtins);
}

class CompiledApp {
  constructor(module, builtins) {
    this.module = module;
    this.builtins = builtins;
  }

  // The second argument is an options object containing:
  // `loadDeferredModules` is a JS function that takes an array of module names
  //   matching wasm files produced by the dart2wasm compiler. It also takes a
  //   callback that should be invoked for each loaded module with 2 arguments:
  //   (1) the module name, (2) the loaded module in a format supported by
  //   `WebAssembly.compile` or `WebAssembly.compileStreaming`. The callback
  //   returns a Promise that resolves to `{module, instance}` (the compiled
  //   `WebAssembly.Module` and instantiated `WebAssembly.Instance`) when the
  //   module is instantiated.
  //   loadDeferredModules should return a Promise that resolves when all the
  //   modules have been loaded and the callback promises have resolved.
  // `loadDeferredId` is a JS function that takes load ID produced by the
  //   compiler when the `use-load-ids` option is passed. Each load ID maps to
  //   one or more wasm files as specified in the emitted JSON file. It also
  //   takes a callback that should be invoked for each loaded module with 2
  //   arguments: (1) the module name, (2) the loaded module in a format
  //   supported by `WebAssembly.compile` or `WebAssembly.compileStreaming`.
  //   The callback returns a Promise that resolves to `{module, instance}`
  //   (the compiled `WebAssembly.Module` and instantiated
  //   `WebAssembly.Instance`) when the module is instantiated.
  //   loadDeferredId should return a Promise that resolves when all the
  //   modules have been loaded and the callback promises have resolved.
  async instantiate(additionalImports, {loadDeferredModules, loadDeferredId} = {}) {
    let dartInstance;

    // Prints to the console
    function printToConsole(value) {
      if (typeof dartPrint == "function") {
        dartPrint(value);
        return;
      }
      if (typeof console == "object" && typeof console.log != "undefined") {
        console.log(value);
        return;
      }
      if (typeof print == "function") {
        print(value);
        return;
      }

      throw "Unable to print message: " + value;
    }

    // A special symbol attached to functions that wrap Dart functions.
    const jsWrappedDartFunctionSymbol = Symbol("JSWrappedDartFunction");

    function finalizeWrapper(dartFunction, wrapped) {
      wrapped.dartFunction = dartFunction;
      wrapped[jsWrappedDartFunctionSymbol] = true;
      return wrapped;
    }

    // Imports
    const dart2wasm = {
            AB: x0 => new Uint16Array(x0),
      AC: (o, start, length) => new Uint8ClampedArray(o.buffer, o.byteOffset + start, length),
      AD: (x0,x1,x2) => x0.addEventListener(x1,x2),
      AE: o => {
        if (o === undefined) return 1;
        var type = typeof o;
        if (type === 'boolean') return 2;
        if (type === 'number') return 3;
        if (type === 'string') return 4;
        if (o instanceof Array) return 5;
        if (ArrayBuffer.isView(o)) {
          if (o instanceof Int8Array) return 6;
          if (o instanceof Uint8Array) return 7;
          if (o instanceof Uint8ClampedArray) return 8;
          if (o instanceof Int16Array) return 9;
          if (o instanceof Uint16Array) return 10;
          if (o instanceof Int32Array) return 11;
          if (o instanceof Uint32Array) return 12;
          if (o instanceof Float32Array) return 13;
          if (o instanceof Float64Array) return 14;
          if (o instanceof DataView) return 15;
        }
        if (o instanceof ArrayBuffer) return 16;
        // Feature check for `SharedArrayBuffer` before doing a type-check.
        if (globalThis.SharedArrayBuffer !== undefined &&
            o instanceof SharedArrayBuffer) {
            return 17;
        }
        if (o instanceof Promise) return 18;
        return 19;
      },
      AF: x0 => x0.flags,
      AG: (d, digits) => d.toFixed(digits),
      AH: x0 => x0.arrayBuffer(),
      AI: (x0,x1) => x0.createImageBitmap(x1),
      AJ: x0 => x0.ctrlKey,
      B: s => printToConsole(s),
      BB: x0 => new Int32Array(x0),
      BC: (o, start, length) => new Uint8Array(o.buffer, o.byteOffset + start, length),
      BD: (x0,x1,x2) => x0.setAttribute(x1,x2),
      BE: (x0,x1,x2,x3) => x0.register(x1,x2,x3),
      BF: (s, m) => {
        try {
          return new RegExp(s, m);
        } catch (e) {
          return String(e);
        }
      },
      BG: x0 => x0.maxHeight,
      BH: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof ArrayBuffer) return 1;
        if (globalThis.SharedArrayBuffer !== undefined &&
            o instanceof SharedArrayBuffer) {
          return 2;
        }
        return 3;
      },
      BI: x0 => new Blob(x0),
      BJ: x0 => x0.isComposing,
      C: Function.prototype.call.bind(Number.prototype.toString),
      CB: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const getValue = dartInstance.exports.$wasmI32ArrayGet;
        for (let i = 0; i < length; i++) {
          jsArray[jsArrayOffset + i] = getValue(wasmArray, wasmArrayOffset + i);
        }
      },
      CC: (o, start, length) => new Int8Array(o.buffer, o.byteOffset + start, length),
      CD: (x0,x1) => x0.closest(x1),
      CE: () => globalThis.window.FinalizationRegistry,
      CF: o => o instanceof RegExp,
      CG: x0 => x0.maxWidth,
      CH: x0 => x0.status,
      CI: x0 => x0.close(),
      CJ: x0 => x0.code,
      D: Function.prototype.call.bind(BigInt.prototype.toString),
      DB: x0 => new Uint32Array(x0),
      DC: (x0,x1) => x0.querySelector(x1),
      DD: (ms, c) =>
      setTimeout(() => dartInstance.exports.$invokeCallback(c),ms),
      DE: x0 => new window.FinalizationRegistry(x0),
      DF: (x0,x1) => x0.error(x1),
      DG: x0 => x0.minHeight,
      DH: (x0,x1) => x0.fetch(x1),
      DI: x0 => x0.naturalHeight,
      DJ: x0 => x0.repeat,
      E: (exn) => {
        let stackString = exn.toString();
        let frames = stackString.split('\n');
        let drop = 4;
        if (frames[0].startsWith('Error')) {
            drop += 1;
        }
        return frames.slice(drop).join('\n');
      },
      EB: x0 => new Float32Array(x0),
      EC: (x0,x1) => x0.item(x1),
      ED: (handle) => clearTimeout(handle),
      EE: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      EF: () => globalThis.console,
      EG: x0 => x0.minWidth,
      EH: x0 => x0.content,
      EI: x0 => x0.naturalWidth,
      EJ: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      F: o => String(o),
      FB: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const getValue = dartInstance.exports.$wasmF32ArrayGet;
        for (let i = 0; i < length; i++) {
          jsArray[jsArrayOffset + i] = getValue(wasmArray, wasmArrayOffset + i);
        }
      },
      FC: x0 => x0.length,
      FD: x0 => x0.maxTouchPoints,
      FE: (x0,x1) => x0.unregister(x1),
      FF: s => s.trimRight(),
      FG: (x0,x1) => x0.removeProperty(x1),
      FH: x0 => x0.document,
      FI: (x0,x1) => { x0.src = x1 },
      FJ: x0 => x0.userAgent,
      G: () => new Error().stack,
      GB: x0 => new Float64Array(x0),
      GC: (x0,x1) => x0.querySelectorAll(x1),
      GD: x0 => x0.platform,
      GE: x0 => x0.preventDefault(),
      GF: x0 => x0.blur(),
      GG: (x0,x1) => x0.add(x1),
      GH: () => typeof dartUseDateNowForTicks !== "undefined",
      GI: x0 => x0.displayHeight,
      GJ: x0 => x0.navigator,
      H: s => JSON.stringify(s),
      HB: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const getValue = dartInstance.exports.$wasmF64ArrayGet;
        for (let i = 0; i < length; i++) {
          jsArray[jsArrayOffset + i] = getValue(wasmArray, wasmArrayOffset + i);
        }
      },
      HC: (x0,x1) => x0.getAttribute(x1),
      HD: s => new Date(s * 1000).getTimezoneOffset() * 60,
      HE: x0 => x0.parent,
      HF: (x0,x1) => x0.setPointerCapture(x1),
      HG: x0 => x0.data,
      HH: () => Date.now(),
      HI: x0 => x0.displayWidth,
      HJ: (x0,x1,x2,x3) => x0.open(x1,x2,x3),
      I: Function.prototype.call.bind(Number.prototype.toString),
      IB: x0 => new ArrayBuffer(x0),
      IC: x0 => x0.remove(),
      ID: Date.now,
      IE: x0 => x0.timeStamp,
      IF: x0 => x0.button,
      IG: (x0,x1) => x0.removeAttribute(x1),
      IH: () => 1000 * performance.now(),
      II: x0 => x0.duration,
      IJ: () => globalThis.window,
      J: Function.prototype.call.bind(String.prototype.indexOf),
      JB: (x0,x1,x2) => new Uint8Array(x0,x1,x2),
      JC: (x0,x1) => x0.appendChild(x1),
      JD: (x0,x1) => x0.contains(x1),
      JE: (x0,x1) => x0.hasAttribute(x1),
      JF: (x0,x1) => x0.prepend(x1),
      JG: (x0,x1) => { x0.value = x1 },
      JH: (x0,x1) => x0.decode(x1),
      JI: (x0,x1) => x0.decode(x1),
      JJ: x0 => x0.extraAssets,
      K: (s, p, i) => s.lastIndexOf(p, i),
      KB: (x0,x1,x2) => new DataView(x0,x1,x2),
      KC: (x0,x1) => x0.append(x1),
      KD: (decoder, codeUnits) => decoder.decode(codeUnits),
      KE: x0 => x0.type,
      KF: x0 => x0.parentElement,
      KG: (x0,x1) => { x0.value = x1 },
      KH: (x0,x1,x2) => x0.slice(x1,x2),
      KI: (x0,x1) => ({frameIndex: x0,completeFramesOnly: x1}),
      KJ: x0 => x0.fontManifest,
      L: (exn) => {
        if (exn instanceof Error) {
          return exn.stack;
        } else {
          return null;
        }
      },
      LB: (o, p) => o[p],
      LC: (x0,x1,x2,x3) => x0.setProperty(x1,x2,x3),
      LD: () => new TextDecoder("utf-8", {fatal: true}),
      LE: (x0,x1) => x0.getModifierState(x1),
      LF: x0 => x0.innerHeight,
      LG: x0 => x0.value,
      LH: x0 => new Uint8Array(x0),
      LI: x0 => x0.image,
      LJ: x0 => x0.assetManifest,
      M: o => o === undefined,
      MB: (o) => new DataView(o.buffer, o.byteOffset, o.byteLength),
      MC: x0 => x0.style,
      MD: () => new TextDecoder("utf-8", {fatal: false}),
      ME: x0 => x0.buttons,
      MF: x0 => x0.innerWidth,
      MG: x0 => x0.selectionDirection,
      MH: (x0,x1) => x0.adoptText(x1),
      MI: x0 => x0.close(),
      MJ: x0 => x0.buildConfig,
      N: (c) =>
      queueMicrotask(() => dartInstance.exports.$invokeCallback(c)),
      NB: Function.prototype.call.bind(Object.getOwnPropertyDescriptor(DataView.prototype, 'byteLength').get),
      NC: x0 => x0.debugShowSemanticsNodes,
      ND: (helper, jsTypedArray, jsOffset, wasmArray, wasmArrayOffset, length) => {
        if (length <= 24) {
          const buffer = helper.buffer;
          for (let i = 0; i < length; i++) {
            buffer[i] = jsTypedArray[jsOffset + i];
          }
          helper.toArray(wasmArray, wasmArrayOffset, length);
          return;
        }
        for (let i = 0; i < length; i += 65536) {
          const start = jsOffset + i;
          const n = Math.min(length - i, 65536);
          // Avoid allocating a view when copying a whole (small) array.
          const whole = start === 0 && n === jsTypedArray.length;
          helper.buffer.set(
            whole ? jsTypedArray : jsTypedArray.subarray(start, start + n),
          );
          helper.toArray(wasmArray, wasmArrayOffset + i, n);
        }
      },
      NE: x0 => x0.ctrlKey,
      NF: x0 => x0.height,
      NG: x0 => x0.selectionStart,
      NH: x0 => x0.first(),
      NI: x0 => new window.ImageDecoder(x0),
      NJ: x0 => x0.getReader(),
      O: (x0,x1) => x0.didCreateEngineInitializer(x1),
      OB: o => o.byteOffset,
      OC: o => o,
      OD: (s) => +s,
      OE: x0 => x0.getBoundingClientRect(),
      OF: x0 => x0.width,
      OG: x0 => x0.selectionEnd,
      OH: x0 => x0.next(),
      OI: (x0,x1,x2,x3) => ({type: x0,data: x1,premultiplyAlpha: x2,colorSpaceConversion: x3}),
      OJ: x0 => x0.value,
      P: (x0,x1) => ({initializeEngine: x0,autoStart: x1}),
      PB: o => o.buffer,
      PC: o => {
        if (o === undefined || o === null) return 0;
        if (typeof o === 'boolean') return 1;
        return 2;
      },
      PD: s => {
        if (!/^\s*[+-]?(?:Infinity|NaN|(?:\.\d+|\d+(?:\.\d*)?)(?:[eE][+-]?\d+)?)\s*$/.test(s)) {
          return NaN;
        }
        return parseFloat(s);
      },
      PE: x0 => x0.y,
      PF: x0 => x0.clientHeight,
      PG: x0 => x0.value,
      PH: x0 => x0.current(),
      PI: x0 => x0.name,
      PJ: x0 => x0.done,
      Q: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      QB: Function.prototype.call.bind(DataView.prototype.getUint8),
      QC: (x0,x1) => x0.warn(x1),
      QD: s => s.trim(),
      QE: x0 => x0.x,
      QF: x0 => x0.clientWidth,
      QG: x0 => x0.selectionDirection,
      QH: (x0,x1) => new Intl.v8BreakIterator(x0,x1),
      QI: x0 => x0.repetitionCount,
      QJ: x0 => x0.read(),
      R: (wasmFunction,f) => finalizeWrapper(f, function() { return wasmFunction(f,arguments.length) }),
      RB: (b, o) => new DataView(b, o),
      RC: x0 => x0.console,
      RD: x0 => x0.classList,
      RE: x0 => x0.top,
      RF: x0 => x0.isConnected,
      RG: x0 => x0.selectionStart,
      RH: x0 => x0.v8BreakIterator,
      RI: x0 => x0.frameCount,
      RJ: x0 => x0.body,
      S: x0 => new Promise(x0),
      SB: (b, o, l) => new DataView(b, o, l),
      SC: () => globalThis.window,
      SD: x0 => x0.relatedTarget,
      SE: x0 => x0.left,
      SF: x0 => x0.unicode,
      SG: x0 => x0.selectionEnd,
      SH: () => globalThis.Intl,
      SI: x0 => x0.selectedTrack,
      SJ: (x0,x1) => new OffscreenCanvas(x0,x1),
      T: (wasmFunction,f) => finalizeWrapper(f, function(x0,x1) { return wasmFunction(f,arguments.length,x0,x1) }),
      TB: Function.prototype.call.bind(DataView.prototype.getFloat64),
      TC: (o, c) => o instanceof c,
      TD: x0 => x0.hasFocus(),
      TE: x0 => x0.scrollTop,
      TF: x0 => x0.index,
      TG: (x0,x1) => { x0.name = x1 },
      TH: (x0,x1) => x0.segment(x1),
      TI: x0 => x0.completed,
      TJ: x0 => x0.assetBase,
      U: (x0,x1,x2) => x0.call(x1,x2),
      UB: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Float64Array) return 1;
        return 2;
      },
      UC: (string, token) => string.split(token),
      UD: x0 => x0.shiftKey,
      UE: x0 => x0.offsetTop,
      UF: (x0,x1) => { x0.lastIndex = x1 },
      UG: (x0,x1) => { x0.placeholder = x1 },
      UH: x0 => x0.index,
      UI: x0 => x0.ready,
      UJ: x0 => x0.loader,
      V: (constructor, args) => {
        const factoryFunction = constructor.bind.apply(
            constructor, [null, ...args]);
        return new factoryFunction();
      },
      VB: Function.prototype.call.bind(DataView.prototype.setFloat64),
      VC: (a, i) => a[i],
      VD: x0 => x0.body,
      VE: x0 => x0.scrollLeft,
      VF: x0 => x0.dotAll,
      VG: (x0,x1) => { x0.autocomplete = x1 },
      VH: x0 => x0.next(),
      VI: x0 => x0.tracks,
      VJ: () => globalThis._flutter,
      W: x0 => new Array(x0),
      WB: (t, s) => t.set(s),
      WC: a => a.length,
      WD: x0 => x0.visibilityState,
      WE: x0 => x0.offsetLeft,
      WF: x0 => x0.ignoreCase,
      WG: (x0,x1) => { x0.type = x1 },
      WH: x0 => x0.value,
      WI: () => globalThis.window.ImageDecoder,
      X: o => [o],
      XB: Function.prototype.call.bind(DataView.prototype.setFloat32),
      XC: o => o instanceof Array,
      XD: (x0,x1,x2) => x0.removeEventListener(x1,x2),
      XE: x0 => x0.offsetParent,
      XF: x0 => x0.multiline,
      XG: (x0,x1) => { x0.name = x1 },
      XH: x0 => x0.done,
      XI: (x0,x1,x2) => x0.insertBefore(x1,x2),
      Y: (o0, o1) => [o0, o1],
      YB: Function.prototype.call.bind(DataView.prototype.getFloat32),
      YC: x0 => x0.userAgent,
      YD: x0 => x0.disconnect(),
      YE: x0 => x0.offsetY,
      YF: x0 => x0.head,
      YG: (x0,x1) => { x0.placeholder = x1 },
      YH: (o, m, a) => o[m].apply(o, a),
      YI: x0 => x0.id,
      Z: (o0, o1, o2) => [o0, o1, o2],
      ZB: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Float32Array) return 1;
        return 2;
      },
      ZC: x0 => x0.navigator,
      ZD: x0 => new Intl.Locale(x0),
      ZE: x0 => x0.offsetX,
      ZF: (x0,x1) => { x0.content = x1 },
      ZG: (x0,x1) => { x0.tabIndex = x1 },
      ZH: x0 => x0.iterator,
      ZI: x0 => x0.offsetHeight,
      a: (o0, o1, o2, o3) => [o0, o1, o2, o3],
      aB: Function.prototype.call.bind(DataView.prototype.getUint32),
      aC: Function.prototype.call.bind(String.prototype.toLowerCase),
      aD: x0 => x0.region,
      aE: (o, p, r) => o.replaceAll(p, () => r),
      aF: (x0,x1) => { x0.name = x1 },
      aG: (x0,x1) => { x0.scrollTop = x1 },
      aH: () => globalThis.Symbol,
      aI: x0 => x0.offsetWidth,
      b: (x0,x1,x2) => { x0[x1] = x2 },
      bB: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Uint32Array) return 1;
        return 2;
      },
      bC: Object.is,
      bD: x0 => x0.script,
      bE: x0 => x0.deltaMode,
      bF: (x0,x1) => x0.removeChild(x1),
      bG: (x0,x1,x2) => x0.setSelectionRange(x1,x2),
      bH: (x0,x1) => new Intl.Segmenter(x0,x1),
      bI: x0 => x0.stopPropagation(),
      c: o => o,
      cB: Function.prototype.call.bind(DataView.prototype.getInt32),
      cC: x0 => x0.vendor,
      cD: x0 => x0.language,
      cE: x0 => x0.deltaY,
      cF: x0 => x0.firstChild,
      cG: (x0,x1,x2) => x0.setSelectionRange(x1,x2),
      cH: x0 => x0.Segmenter,
      cI: x0 => x0.disabled,
      d: (o, p) => o[p],
      dB: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Int32Array) return 1;
        return 2;
      },
      dC: (x0,x1) => x0.createTextNode(x1),
      dD: x0 => x0.languages,
      dE: x0 => x0.deltaX,
      dF: x0 => x0.viewConstraints,
      dG: s => {
        if (/[[\]{}()*+?.\\^$|]/.test(s)) {
            s = s.replace(/[[\]{}()*+?.\\^$|]/g, '\\$&');
        }
        return s;
      },
      dH: x0 => x0.buffer,
      dI: (x0,x1) => { x0.min = x1 },
      e: () => globalThis,
      eB: Function.prototype.call.bind(DataView.prototype.getUint16),
      eC: (x0,x1) => { x0.id = x1 },
      eD: (x0,x1) => x0.observe(x1),
      eE: x0 => x0.wheelDeltaY,
      eF: x0 => x0.hostElement,
      eG: x0 => x0.keyCode,
      eH: x0 => x0.wasmMemory,
      eI: (x0,x1) => { x0.max = x1 },
      f: (x0,x1) => ({addView: x0,removeView: x1}),
      fB: o => o instanceof Uint16Array,
      fC: (x0,x1) => { x0.nonce = x1 },
      fD: x0 => new ResizeObserver(x0),
      fE: x0 => x0.wheelDeltaX,
      fF: x0 => ({runApp: x0}),
      fG: (x0,x1) => x0.scrollIntoView(x1),
      fH: () => globalThis.window._flutter_skwasmInstance,
      fI: (x0,x1) => { x0.disabled = x1 },
      g: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      gB: Function.prototype.call.bind(DataView.prototype.getInt16),
      gC: x0 => x0.nonce,
      gD: (wasmFunction,f) => finalizeWrapper(f, function(x0,x1) { return wasmFunction(f,arguments.length,x0,x1) }),
      gE: x0 => x0.bottom,
      gF: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      gG: x0 => x0.multiViewEnabled,
      gH: () => new TextDecoder(),
      gI: (x0,x1) => { x0.scrollLeft = x1 },
      h: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      hB: o => o instanceof Int16Array,
      hC: () => globalThis.window.flutterConfiguration,
      hD: (x0,x1) => x0.getPropertyValue(x1),
      hE: x0 => x0.right,
      hF: Function.prototype.call.bind(DataView.prototype.getBigInt64),
      hG: (x0,x1) => x0.replaceWith(x1),
      hH: (a, i) => a.splice(i, 1),
      hI: (x0,x1) => { x0.spellcheck = x1 },
      i: (l, r) => l === r,
      iB: o => o instanceof Uint8ClampedArray,
      iC: (x0,x1) => x0.attachShadow(x1),
      iD: x0 => globalThis.parseFloat(x0),
      iE: x0 => x0.clientY,
      iF: (o, start, length) => new BigInt64Array(o.buffer, o.byteOffset + start, length),
      iG: (x0,x1) => { x0.className = x1 },
      iH: a => a.pop(),
      iI: (x0,x1) => { x0.disabled = x1 },
      j: x0 => x0.random(),
      jB: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Uint8Array) return 1;
        return 2;
      },
      jC: (x0,x1) => x0.createElement(x1),
      jD: (x0,x1) => x0.getComputedStyle(x1),
      jE: x0 => x0.clientX,
      jF: (x0,x1,x2,x3) => x0.pushState(x1,x2,x3),
      jG: (x0,x1) => { x0.action = x1 },
      jH: (map, o, v) => map.set(o, v),
      jI: x0 => x0.debugSkipFontRetryDelay,
      k: o => o,
      kB: Function.prototype.call.bind(DataView.prototype.setInt32),
      kC: x0 => x0.scale,
      kD: x0 => x0.documentElement,
      kE: x0 => x0.changedTouches,
      kF: x0 => x0.history,
      kG: (x0,x1) => { x0.method = x1 },
      kH: (map, o) => map.get(o),
      kI: x0 => x0.fontFallbackBaseUrl,
      l: o => {
        if (o === undefined || o === null) return 0;
        if (typeof o === 'number') return 1;
        return 2;
      },
      lB: Function.prototype.call.bind(DataView.prototype.setUint32),
      lC: x0 => x0.visualViewport,
      lD: (x0,x1) => x0.get(x1),
      lE: x0 => x0.key,
      lF: x0 => x0.search,
      lG: (x0,x1) => { x0.noValidate = x1 },
      lH: () => new WeakMap(),
      lI: x0 => x0.language,
      m: () => globalThis.Math,
      mB: Function.prototype.call.bind(DataView.prototype.setInt16),
      mC: x0 => x0.devicePixelRatio,
      mD: x0 => x0.computedStyleMap(),
      mE: x0 => x0.identifier,
      mF: x0 => x0.location,
      mG: x0 => x0.click(),
      mH: x0 => new WeakRef(x0),
      mI: (x0,x1,x2,x3,x4,x5,x6,x7,x8,x9) => x0.drawImage(x1,x2,x3,x4,x5,x6,x7,x8,x9),
      n: (x0,x1,x2,x3) => x0.addEventListener(x1,x2,x3),
      nB: Function.prototype.call.bind(DataView.prototype.setUint16),
      nC: x0 => x0.height,
      nD: (o, p) => p in o,
      nE: x0 => x0.touches,
      nF: x0 => x0.pathname,
      nG: (x0,x1) => x0.getElementsByClassName(x1),
      nH: x0 => x0.deref(),
      nI: (x0,x1) => x0.getContext(x1),
      o: b => !!b,
      oB: Function.prototype.call.bind(DataView.prototype.setUint8),
      oC: x0 => x0.width,
      oD: (x0,x1) => { x0.textContent = x1 },
      oE: x0 => x0.pressure,
      oF: (x0,x1,x2,x3) => x0.replaceState(x1,x2,x3),
      oG: (x0,x1) => x0.dispatchEvent(x1),
      oH: () => globalThis.WeakRef,
      oI: (x0,x1) => { x0.height = x1 },
      p: () => globalThis.document,
      pB: Function.prototype.call.bind(DataView.prototype.setInt8),
      pC: x0 => x0.screen,
      pD: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      pE: x0 => x0.tiltY,
      pF: o => Object.keys(o),
      pG: (x0,x1) => x0.createEvent(x1),
      pH: (o, offsetInBytes, lengthInBytes) => {
        var dst = new ArrayBuffer(lengthInBytes);
        new Uint8Array(dst).set(new Uint8Array(o, offsetInBytes, lengthInBytes));
        return new DataView(dst);
      },
      pI: (x0,x1) => { x0.width = x1 },
      q: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      qB: Function.prototype.call.bind(DataView.prototype.getInt8),
      qC: (string, times) => string.repeat(times),
      qD: x0 => x0.matches,
      qE: x0 => x0.tiltX,
      qF: o => {
        const proto = Object.getPrototypeOf(o);
        return proto === Object.prototype || proto === null;
      },
      qG: (x0,x1,x2,x3) => x0.initEvent(x1,x2,x3),
      qH: (a, s, e) => a.slice(s, e),
      qI: (x0,x1) => x0.transferFromImageBitmap(x1),
      r: (x0,x1) => x0.focus(x1),
      rB: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Int8Array) return 1;
        return 2;
      },
      rC: o => {
        if (o === null || o === undefined) return 0;
        if (typeof(o) === 'string') return 1;
        return 2;
      },
      rD: (x0,x1) => x0.matchMedia(x1),
      rE: x0 => x0.pointerType,
      rF: x0 => x0.state,
      rG: x0 => x0.readText(),
      rH: (x0,x1,x2,x3,x4) => x0.play(x1,x2,x3,x4),
      rI: x0 => x0.rasterEndMilliseconds,
      s: () => ({}),
      sB: (helper, jsTypedArray, jsOffset, wasmArray, wasmArrayOffset, length) => {
        if (length <= 24) {
          helper.fromArray(wasmArray, wasmArrayOffset, length);
          const buffer = helper.buffer;
          for (let i = 0; i < length; i++) {
            jsTypedArray[jsOffset + i] = buffer[i];
          }
          return;
        }
        for (let i = 0; i < length; i += 65536) {
          const n = Math.min(length - i, 65536);
          helper.fromArray(wasmArray, wasmArrayOffset + i, n);
          jsTypedArray.set(helper.buffer.subarray(0, n), jsOffset + i);
        }
      },
      sC: x0 => x0.tabIndex,
      sD: x0 => x0.matches,
      sE: x0 => x0.pointerId,
      sF: x0 => x0.hash,
      sG: x0 => x0.clipboard,
      sH: (x0,x1) => x0.setTheme(x1),
      sI: x0 => x0.rasterStartMilliseconds,
      t: (o, p, v) => o[p] = v,
      tB: (moduleBytes, length) => {
        const getByte = dartInstance.exports.$wasmI8ArrayGet;
        const bytes = Uint8Array.from(
          { length },
          (_, i) => getByte(moduleBytes, i),
        );
        const { memory, toArray, fromArray } = new WebAssembly.Instance(
          new WebAssembly.Module(bytes),
        ).exports;
        return { buffer: new Uint8Array(memory.buffer), toArray, fromArray };
      },
      tC: (x0,x1) => x0.contains(x1),
      tD: f => f.dartFunction,
      tE: x0 => x0.getCoalescedEvents(),
      tF: x0 => x0.state,
      tG: (x0,x1) => x0.writeText(x1),
      tH: (x0,x1) => x0.setMuted(x1),
      tI: x0 => x0.imageBitmaps,
      u: () => [],
      uB: (o, start, length) => new Float64Array(o.buffer, o.byteOffset + start, length),
      uC: x0 => x0.activeElement,
      uD: o => typeof o === 'function' && o[jsWrappedDartFunctionSymbol] === true,
      uE: s => s.trimLeft(),
      uF: (x0,x1) => x0.go(x1),
      uG: x0 => x0.unlock(),
      uH: () => globalThis._slidePuzzleFoley,
      uI: x0 => x0.canvasKitMaximumSurfaces,
      v: (a, i) => a.push(i),
      vB: (o, start, length) => new Float32Array(o.buffer, o.byteOffset + start, length),
      vC: x0 => x0.parentNode,
      vD: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      vE: s => s.toUpperCase(),
      vF: (x0,x1) => x0.querySelectorAll(x1),
      vG: (x0,x1) => x0.lock(x1),
      vH: (x0,x1,x2) => x0.set(x1,x2),
      vI: x0 => x0.hostElement,
      w: x0 => new Int8Array(x0),
      wB: (o, start, length) => new Uint32Array(o.buffer, o.byteOffset + start, length),
      wC: x0 => x0.tagName,
      wD: (wasmFunction,f) => finalizeWrapper(f, function(x0,x1) { return wasmFunction(f,arguments.length,x0,x1) }),
      wE: (x0,x1) => x0.test(x1),
      wF: (x0,x1) => x0.requestAnimationFrame(x1),
      wG: x0 => x0.orientation,
      wH: x0 => x0.close(),
      wI: x0 => x0.location,
      x: x0 => new Uint8Array(x0),
      xB: (o, start, length) => new Int32Array(o.buffer, o.byteOffset + start, length),
      xC: x0 => x0.target,
      xD: (p, s, f) => p.then(s, (e) => f(e, e === undefined)),
      xE: (x0,x1) => x0[x1],
      xF: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      xG: (x0,x1) => x0.querySelector(x1),
      xH: x0 => x0.height,
      xI: (x0,x1) => x0.getModifierState(x1),
      y: x0 => new Uint8ClampedArray(x0),
      yB: (o, start, length) => new Uint16Array(o.buffer, o.byteOffset + start, length),
      yC: x0 => x0.clientY,
      yD: (o, i) => o[i],
      yE: x0 => x0.length,
      yF: x0 => x0.now(),
      yG: (x0,x1) => { x0.title = x1 },
      yH: x0 => x0.width,
      yI: x0 => x0.metaKey,
      z: x0 => new Int16Array(x0),
      zB: (o, start, length) => new Int16Array(o.buffer, o.byteOffset + start, length),
      zC: x0 => x0.clientX,
      zD: o => o.length,
      zE: (x0,x1) => x0.exec(x1),
      zF: x0 => x0.performance,
      zG: (x0,x1) => x0.vibrate(x1),
      zH: (x0,x1,x2,x3,x4,x5) => x0.createImageBitmap(x1,x2,x3,x4,x5),
      zI: x0 => x0.altKey,

    };

    const baseImports = {
      _: dart2wasm,
      Math: Math,
      Date: Date,
      Object: Object,
      Array: Array,
      Reflect: Reflect,
      WebAssembly: {
        JSTag: WebAssembly.JSTag,
      },
      "": new Proxy({}, { get(_, prop) { return prop; } }),

    };

    

    dartInstance = await WebAssembly.instantiate(this.module, {
      ...baseImports,
      ...additionalImports,
      
    });

    return new InstantiatedApp(this, dartInstance);
  }
}

class InstantiatedApp {
  constructor(compiledApp, instantiatedModule) {
    this.compiledApp = compiledApp;
    this.instantiatedModule = instantiatedModule;
  }

  // Call the main function with the given arguments.
  invokeMain(...args) {
    this.instantiatedModule.exports.$invokeMain(args);
  }
}
