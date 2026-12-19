/**
 * Standard text codec for history index files (history_YYYY_MM.txt.v2.index).
 *
 * Wire format: for each indexed key, three consecutive lines:
 *
 *   <key>
 *   <positionStart>   // offset in timestamps (not bytes)
 *   <length>          // number of timestamps
 *
 * The encoder terminates every triple with '\n'. The decoder also accepts a
 * legacy final triple whose last line ends at EOF (the old writer did not emit
 * a trailing newline); this keeps existing index files fully readable without
 * bumping the '.v2' format or rebuilding indexes.
 *
 * The binary '.v2.data' file (Float64 timestamps) is intentionally untouched;
 * offsets and lengths here are measured in timestamps.
 */

export interface HistoryIndexEntry {
  key: string;
  positionStart: number;
  length: number;
}

export interface HistoryIndexParseResult {
  entries: HistoryIndexEntry[];
  complete: boolean;
}

const CHAR_NEWLINE = 10;
const CHAR_ZERO = 48;
const CHAR_NINE = 57;

/**
 * Parses a non-negative decimal integer. Returns -1 on any invalid input so
 * callers can treat the index as incomplete instead of silently using NaN.
 *
 * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026
 */
function parseNonNegativeInteger(raw: string): number {
  if (raw.length === 0) {
    return -1;
  }
  for (let i = 0; i < raw.length; i++) {
    const code = raw.charCodeAt(i);
    if (code < CHAR_ZERO || code > CHAR_NINE) {
      return -1;
    }
  }
  const parsed = Number.parseInt(raw, 10);
  if (Number.isNaN(parsed) || !Number.isFinite(parsed) || parsed < 0) {
    return -1;
  }
  return parsed;
}

/**
 * Serializes index headers into the standard, newline-terminated format.
 * An empty collection produces an empty string.
 *
 * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026
 */
export function encodeHistoryIndexEntries(entries: HistoryIndexEntry[]): string {
  let result = '';
  for (let i = 0; i < entries.length; i++) {
    const entry = entries[i];
    result += `${entry.key}\n${entry.positionStart}\n${entry.length}\n`;
  }
  return result;
}

/**
 * Parses index headers from disk text.
 *
 * - Standard files (with trailing newline) are parsed completely.
 * - Legacy files written without a trailing newline are also parsed completely:
 *   the third field of the final triple may be terminated by EOF.
 * - Empty lines are ignored; the encoder never writes them.
 * - Malformed input (missing fields, non-numeric or negative numbers, partial
 *   trailing triple) returns complete = false. Entries parsed before the error
 *   are returned for diagnostics, but callers must not use a partial index.
 *
 * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026
 */
export function parseHistoryIndexEntries(text: string): HistoryIndexParseResult {
  const entries: HistoryIndexEntry[] = [];
  const len = text.length;
  let pos = 0;

  while (pos < len) {
    // Skip empty lines defensively. The standard writer emits none.
    if (text.charCodeAt(pos) === CHAR_NEWLINE) {
      pos++;
      continue;
    }

    // Line 1: key. It must be newline-terminated, otherwise the triple is incomplete.
    const keyEnd = text.indexOf('\n', pos);
    if (keyEnd === -1) {
      return { entries: entries, complete: false };
    }
    const key = text.substring(pos, keyEnd);

    // Line 2: positionStart. It must also be newline-terminated.
    const offsetStart = keyEnd + 1;
    const offsetEnd = text.indexOf('\n', offsetStart);
    if (offsetEnd === -1) {
      return { entries: entries, complete: false };
    }
    const offsetText = text.substring(offsetStart, offsetEnd);

    // Line 3: length. Standard files end it with '\n'; legacy files may end at EOF.
    const countStart = offsetEnd + 1;
    let countEnd = text.indexOf('\n', countStart);
    let nextPos: number;
    if (countEnd === -1) {
      countEnd = len;
      nextPos = len;
    } else {
      nextPos = countEnd + 1;
    }
    if (countEnd === countStart) {
      return { entries: entries, complete: false };
    }
    const countText = text.substring(countStart, countEnd);

    const positionStart = parseNonNegativeInteger(offsetText);
    const length = parseNonNegativeInteger(countText);
    if (positionStart < 0 || length < 0) {
      return { entries: entries, complete: false };
    }

    const entry: HistoryIndexEntry = {
      key: key,
      positionStart: positionStart,
      length: length
    };
    entries.push(entry);
    pos = nextPos;
  }

  return { entries: entries, complete: true };
}
