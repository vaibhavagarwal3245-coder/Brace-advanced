// Integrity check for the exception libraries, shared by the app (host.js) and CI (scripts/check_eh_libs.mjs).

/// Returns null, or what is wrong with the `ar` archive. Strict: the last member must end exactly at the end
/// of the file, including the padding byte that follows an odd-sized member.
export function archiveProblem(bytes) {
  const text = (from, length) => String.fromCharCode(...bytes.subarray(from, from + length));
  if (text(0, 8) !== '!<arch>\n') return 'not an ar archive';
  let at = 8, members = 0;
  while (at < bytes.length) {
    if (at + 60 > bytes.length || text(at + 58, 2) !== '`\n') return `bad member header at offset ${at}`;
    const size = Number(text(at + 48, 10).trim());
    if (!Number.isInteger(size) || size < 0) return `bad member size at offset ${at}`;
    const end = at + 60 + size + (size % 2);
    if (end > bytes.length) return `member at offset ${at} needs ${end} bytes, file has ${bytes.length}`;
    at = end;
    members++;
  }
  return members > 1 ? null : 'archive has no members';
}

/// `expected` is the library's entry in eh/manifest.json.
export async function libraryProblem(bytes, expected) {
  if (!expected) return 'not listed in manifest.json';
  if (bytes.length !== expected.size) return `is ${bytes.length} bytes, was built as ${expected.size}`;
  if (globalThis.crypto?.subtle) {
    const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes));
    const hex = [...digest].map((b) => b.toString(16).padStart(2, '0')).join('');
    if (hex !== expected.sha256) return 'content differs from the build (SHA-256 mismatch)';
  }
  return archiveProblem(bytes);
}
