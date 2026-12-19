/**
 * Text value codec for settings entries.
 *
 * Two layers are involved:
 * - encode* / escapeForJson return a JSON-string-escaped fragment (without the
 *   surrounding quotes), ready to be interpolated into the settings JSON.
 * - decode* take a JSON-decoded value (with real newlines) and return logical
 *   values.
 *
 * Array / pair settings use a real newline as the item separator in the decoded
 * value: elements are joined with '\n' before JSON encoding. Therefore elements
 * must be single-line strings; trailing/leading whitespace of each element is
 * trimmed when decoding (existing behavior).
 *
 * Pair settings always store two lines per item. Empty strings are meaningful
 * (for example, a sidebar button without a custom icon), so escaping must be
 * total: an empty string is encoded as an empty fragment, never as "undefined".
 */

/**
 * Predefined lookup table using object property hash lookup for O(1) complexity.
 * @author ChatGLM @ Apr 4 2026
 */
const JSON_ESCAPE_MAP: Record<number, string> = {
  0x5C: '\\\\', // Backslash
  0x22: '\\"', // Double quote
  0x0A: '\\n', // Line feed
  0x0D: '\\r', // Carriage return
  0x09: '\\t', // Tab
  0x08: '\\b', // Backspace
  0x0C: '\\f', // Form feed
};

/**
 * Escapes control characters and characters that must be escaped in JSON strings.
 * This function is total: empty / nullish input returns an empty string.
 *
 * @param str The string to escape.
 * @returns The escaped string; always a string.
 * @author ChatGLM @ Apr 4 2026, modified by DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026 (made total for empty values)
 */
export function escapeForJson(str: string | undefined | null): string {
  if (!str) {
    return '';
  }

  const len = str.length;
  // Pre-allocate array to avoid dynamic expansion overhead from push()
  const result = new Array<string>(len);
  let resultIndex = 0;

  for (let i = 0; i < len; i++) {
    const charCode = str.charCodeAt(i);
    const escaped = JSON_ESCAPE_MAP[charCode];

    if (escaped !== undefined) {
      // Matched common escape characters
      result[resultIndex++] = escaped;
    } else if (charCode < 0x20) {
      // Handle other ASCII control characters (0x00 - 0x1F)
      // Direct string concatenation is slightly faster than padStart here
      const hex = charCode.toString(16);
      result[resultIndex++] = '\\u00' + (hex.length === 1 ? '0' + hex : hex);
    } else {
      // Normal character, push directly to the array
      result[resultIndex++] = str[i];
    }
  }

  return result.join('');
}

/**
 * Encodes a STRING_ARRAY value into the JSON-escaped, newline-separated fragment
 * used inside a settings JSON string. An empty array encodes to an empty string.
 *
 * @param values Logical string-array value.
 * @returns JSON-escaped fragment for the settings file.
 * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026
 */
export function encodeStringArray(values: string[]): string {
  const parts: string[] = [];
  for (let i = 0; i < values.length; i++) {
    parts.push(escapeForJson(values[i]));
  }
  return parts.join('\\n');
}

/**
 * Decodes a STRING_ARRAY value from its JSON-decoded settings value.
 * Empty input decodes to an empty array; each element is trimmed.
 *
 * @param raw JSON-decoded settings value (with real newlines).
 * @returns Logical string-array value.
 * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026
 */
export function decodeStringArray(raw: string): string[] {
  if (!raw) {
    return [];
  }
  return raw.split('\n').map(item => item.trim());
}

/**
 * Encodes a STRING_ARRAY_PAIR value into the JSON-escaped, newline-separated
 * fragment used inside a settings JSON string. Every pair is written as exactly
 * two lines, even when one or both fields are empty.
 *
 * @param pairs Logical pair-array value.
 * @returns JSON-escaped fragment for the settings file.
 * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026
 */
export function encodeStringPairs(pairs: string[][]): string {
  const parts: string[] = [];
  for (let i = 0; i < pairs.length; i++) {
    const pair = pairs[i];
    parts.push(escapeForJson(pair[0]) + '\\n' + escapeForJson(pair[1]));
  }
  return parts.join('\\n');
}

/**
 * Decodes a STRING_ARRAY_PAIR value from its JSON-decoded settings value.
 * Empty input decodes to an empty array. Each field is trimmed; if the input
 * ends with a dangling odd line, its missing second field is normalized to ''.
 *
 * @param raw JSON-decoded settings value (with real newlines).
 * @returns Logical pair-array value, where every pair has exactly two strings.
 * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026
 */
export function decodeStringPairs(raw: string): string[][] {
  if (!raw) {
    return [];
  }
  const seq = raw.split('\n').map(item => item.trim());
  const result: string[][] = [];
  for (let i = 0; i < seq.length; i += 2) {
    result.push([seq[i], i + 1 < seq.length ? seq[i + 1] : '']);
  }
  return result;
}
