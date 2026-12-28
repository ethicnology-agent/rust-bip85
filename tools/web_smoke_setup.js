(() => {
  globalThis.SharedArrayBuffer = undefined;
  const otherBridge = () => { throw new Error("wrong global"); };
  globalThis.wasm_bindgen = otherBridge;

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
