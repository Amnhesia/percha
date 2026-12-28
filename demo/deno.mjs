// Las variables las pone quien carga este archivo, en globalThis.PERCHA_DEMO.
const registro = [], entorno = globalThis.PERCHA_DEMO;
globalThis.Deno = { env: { get: (k) => entorno[k] }, serve: (f) => { registro.push(f); }, registro };
