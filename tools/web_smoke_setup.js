(() => {
  globalThis.SharedArrayBuffer = undefined;
  const otherBridge = () => { throw new Error("wrong global"); };
  globalThis.wasm_bindgen = otherBridge;

  const tamperMode = new URLSearchParams(location.search).get("mode") === "tamper";
  const bindgenName = "bip85_entropy_wasm_bindgen";
  let unownedCalls = 0;
  globalThis.bip85SmokeUnownedCalls = () => unownedCalls;
  globalThis.bip85SmokeHasBindgen = () => bindgenName in globalThis;
  globalThis.bip85SmokeSetUnownedGlobal = (kind) => {
    if (kind === "null") {
      globalThis[bindgenName] = null;
    } else if (kind === "function") {
      globalThis[bindgenName] = () => {
        unownedCalls++;
        throw new Error("unowned BIP85 initializer");
      };
    } else {
      delete globalThis[bindgenName];
    }
  };

  let originalBindgen;
  let tamperCalls = 0;
  globalThis.bip85SmokeTamperCalls = () => tamperCalls;
  globalThis.bip85SmokeReplaceBindgen = () => {
    originalBindgen = globalThis[bindgenName];
    if (typeof originalBindgen !== "function") {
      throw new Error("Expected BIP85 glue to have loaded");
    }
    globalThis[bindgenName] = () => {
      tamperCalls++;
      return Promise.reject(new Error("replaced BIP85 initializer"));
    };
  };
  globalThis.bip85SmokeRestoreBindgen = () => {
    globalThis[bindgenName] = originalBindgen;
  };

  const fetch = globalThis.fetch.bind(globalThis);
  let glueRequests = 0;
  let wasmRequests = 0;
  globalThis.fetch = (input, ...args) => {
    const url = new URL(input instanceof Request ? input.url : input, document.baseURI);
    if (url.pathname.endsWith("/bip85_ffi.js")) {
      glueRequests++;
    }
    if (url.pathname.endsWith("/bip85_ffi_bg.wasm")) {
      wasmRequests++;
      if (!tamperMode && wasmRequests === 1) {
        // Hit a real 302, passing through the loader's original fetch options.
        return fetch(new URL("./redirect_wasm_bg.wasm", url), ...args);
      }
      if (wasmRequests === (tamperMode ? 1 : 2)) {
        const response = new Response(null, {status: 503});
        Object.defineProperty(response, "url", {value: url.href});
        return Promise.resolve(response);
      }
    }
    return fetch(input, ...args);
  };
  globalThis.bip85SmokeGlueRequests = () => glueRequests;
  globalThis.bip85SmokeWasmRequests = () => wasmRequests;
  globalThis.bip85SmokeOtherGlobalUnchanged = () =>
    globalThis.wasm_bindgen === otherBridge;
})();
