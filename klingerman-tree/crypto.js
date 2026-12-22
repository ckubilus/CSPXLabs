/**
 * Client-side archive decryption.
 * PBKDF2-SHA256 -> AES-256-GCM (Web Crypto). Ciphertext includes the 16-byte GCM tag.
 */
(function (root, factory) {
  const api = factory();
  if (typeof module === "object" && module.exports) {
    module.exports = api;
  } else {
    root.FamilyTreeCrypto = api;
  }
})(typeof globalThis !== "undefined" ? globalThis : this, function () {
  function getSubtle(subtle) {
    if (subtle) return subtle;
    const c = globalThis.crypto;
    if (!c || !c.subtle) {
      throw new Error("Web Crypto is not available in this browser.");
    }
    return c.subtle;
  }

  function b64ToBytes(b64) {
    if (typeof b64 !== "string" || !b64) {
      throw new Error("Invalid archive encoding.");
    }
    const binary = globalThis.atob(b64);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i += 1) {
      bytes[i] = binary.charCodeAt(i);
    }
    return bytes;
  }

  function bytesToB64(bytes) {
    let binary = "";
    const arr = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
    for (let i = 0; i < arr.length; i += 1) {
      binary += String.fromCharCode(arr[i]);
    }
    return globalThis.btoa(binary);
  }

  function assertPayload(payload) {
    if (!payload || typeof payload !== "object") {
      throw new Error("Archive payload is missing.");
    }
    if (payload.version !== 1) {
      throw new Error("Unsupported archive version.");
    }
    if (payload.kdf !== "PBKDF2" || payload.hash !== "SHA-256") {
      throw new Error("Unsupported key derivation.");
    }
    if (payload.cipher !== "AES-256-GCM") {
      throw new Error("Unsupported cipher.");
    }
    const iterations = Number(payload.iterations);
    if (!Number.isFinite(iterations) || iterations < 1) {
      throw new Error("Invalid iteration count.");
    }
    return iterations;
  }

  async function deriveAesKey(passphrase, saltBytes, iterations, subtle) {
    const encoder = new TextEncoder();
    const material = await subtle.importKey(
      "raw",
      encoder.encode(passphrase),
      "PBKDF2",
      false,
      ["deriveKey"]
    );
    return subtle.deriveKey(
      {
        name: "PBKDF2",
        salt: saltBytes,
        iterations,
        hash: "SHA-256",
      },
      material,
      { name: "AES-GCM", length: 256 },
      false,
      ["decrypt", "encrypt"]
    );
  }

  async function decryptArchive(passphrase, payload, subtle) {
    if (typeof passphrase !== "string" || passphrase.length === 0) {
      const err = new Error("Enter the archive passphrase.");
      err.code = "EMPTY_PASSPHRASE";
      throw err;
    }
    const iterations = assertPayload(payload);
    const cryptoSubtle = getSubtle(subtle);
    const salt = b64ToBytes(payload.salt);
    const iv = b64ToBytes(payload.iv);
    const ciphertext = b64ToBytes(payload.ciphertext);
    const key = await deriveAesKey(passphrase, salt, iterations, cryptoSubtle);
    let plainBuffer;
    try {
      plainBuffer = await cryptoSubtle.decrypt(
        { name: "AES-GCM", iv },
        key,
        ciphertext
      );
    } catch (cause) {
      const err = new Error("That passphrase did not unlock the archive.");
      err.code = "BAD_PASSPHRASE";
      err.cause = cause;
      throw err;
    }
    const text = new TextDecoder("utf-8").decode(plainBuffer);
    try {
      return JSON.parse(text);
    } catch (cause) {
      const err = new Error("The archive could not be read after unlocking.");
      err.code = "BAD_PAYLOAD";
      err.cause = cause;
      throw err;
    }
  }

  async function encryptArchive(passphrase, data, options) {
    const opts = options || {};
    const iterations = opts.iterations || 600000;
    const cryptoSubtle = getSubtle(opts.subtle);
    const cryptoObj = globalThis.crypto;
    const salt = opts.salt || cryptoObj.getRandomValues(new Uint8Array(16));
    const iv = opts.iv || cryptoObj.getRandomValues(new Uint8Array(12));
    const key = await deriveAesKey(passphrase, salt, iterations, cryptoSubtle);
    const encoded = new TextEncoder().encode(JSON.stringify(data));
    const cipherBuffer = await cryptoSubtle.encrypt(
      { name: "AES-GCM", iv },
      key,
      encoded
    );
    return {
      version: 1,
      kdf: "PBKDF2",
      hash: "SHA-256",
      iterations,
      cipher: "AES-256-GCM",
      salt: bytesToB64(salt),
      iv: bytesToB64(iv),
      ciphertext: bytesToB64(new Uint8Array(cipherBuffer)),
    };
  }

  return {
    decryptArchive,
    encryptArchive,
    b64ToBytes,
    bytesToB64,
  };
});
