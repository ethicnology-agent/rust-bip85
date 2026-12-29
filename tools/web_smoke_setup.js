(() => {
  globalThis.SharedArrayBuffer = undefined;
  const otherBridge = () => { throw new Error("wrong global"); };
  globalThis.wasm_bindgen = otherBridge;

  let unownedCalls = 0;
  globalThis.bip85SmokeUnownedCalls = () => unownedCalls;
  globalThis.bip85SmokeSetUnownedGlobal = (installed) => {
    if (installed) {
      globalThis.bip85_entropy_wasm_bindgen = () => {
        unownedCalls++;
        throw new Error("unowned BIP85 initializer");
      };
    } else {
      delete globalThis.bip85_entropy_wasm_bindgen;
    }
  };

  const fetch = globalThis.fetch.bind(globalThis);
  let wasmRequests = 0;
  globalThis.fetch = (input, ...args) => {
    const url = new URL(input instanceof Request ? input.url : input, document.baseURI);
    if (url.pathname.endsWith("/bip85_ffi_bg.wasm") && ++wasmRequests === 1) {
      return Promise.resolve(new Response(null, {status: 503}));
    }
    return fetch(input, ...args);
  };
  globalThis.bip85SmokeWasmRequests = () => wasmRequests;
  globalThis.bip85SmokeOtherGlobalUnchanged = () =>
    globalThis.wasm_bindgen === otherBridge;
})();
