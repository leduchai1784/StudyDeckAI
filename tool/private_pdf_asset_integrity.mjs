// Build-only portable exact byte/integrity checks. No runtime or provider use.
import {createHash} from "node:crypto";
import {chmodSync, constants, copyFileSync, lstatSync, readFileSync, writeFileSync} from "node:fs";
import {join} from "node:path";

const names = ["bridge.mjs", "vendor/pdf.mjs", "vendor/pdf.worker.mjs", "vendor/LICENSE", "vendor/VERSION"];
const [operation, ...args] = process.argv.slice(2);
const fail = () => { throw new Error("Private PDF asset integrity check failed"); };
function bytes(path) {
  const stat = lstatSync(path);
  if (!stat.isFile() || stat.isSymbolicLink() || stat.size === 0) fail();
  return readFileSync(path);
}
function digest(algorithm, data, encoding) {
  return createHash(algorithm).update(data).digest(encoding);
}
function manifest(root) {
  return names.map(name => digest("sha256", bytes(join(root, name)), "hex") + "  " + name + "\n").join("");
}
switch (operation) {
  case "same":
    if (args.length !== 2 || !bytes(args[0]).equals(bytes(args[1]))) fail();
    break;
  case "copy":
    if (args.length !== 2) fail();
    bytes(args[0]);
    copyFileSync(args[0], args[1], constants.COPYFILE_EXCL);
    chmodSync(args[1], 0o644);
    if (!bytes(args[0]).equals(bytes(args[1]))) fail();
    break;
  case "sha512":
    if (args.length !== 1) fail();
    process.stdout.write("sha512-" + digest("sha512", bytes(args[0]), "base64"));
    break;
  case "manifest-write":
    if (args.length !== 1) fail();
    writeFileSync(join(args[0], "SHA256SUMS"), manifest(args[0]), {flag:"wx",mode:0o644});
    break;
  case "manifest-verify":
    if (args.length !== 1 ||
        !bytes(join(args[0], "SHA256SUMS")).equals(Buffer.from(manifest(args[0])))) fail();
    break;
  default:
    fail();
}
