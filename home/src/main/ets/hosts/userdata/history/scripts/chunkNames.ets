/**
 * Naming helpers for history chunk files.
 *
 * A history chunk file is named "history_YYYY_MM.txt", where YYYY is the UTC
 * year and MM is a two-digit UTC month (01-12). Both the historian's directory
 * scan and meowHistoryChunk use this single parser so that unknown or temporary
 * files are never mistaken for history chunks.
 */

export interface HistoryChunkNameParts {
  year: number;
  month: number;
}

/**
 * Parses a history chunk filename. Returns undefined if the name is not a
 * standard "history_YYYY_MM.txt" name or if the month is outside 01-12.
 *
 * @param chunkName Basename of a history chunk file.
 * @returns Parsed UTC year/month, or undefined when invalid.
 * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026
 */
export function parseHistoryChunkName(chunkName: string): HistoryChunkNameParts | undefined {
  const match = chunkName.match(/^history_(\d{4})_(\d{2})\.txt$/);
  if (!match) {
    return undefined;
  }

  const year = parseInt(match[1], 10);
  const month = parseInt(match[2], 10);
  if (month < 1 || month > 12) {
    return undefined;
  }

  return { year: year, month: month };
}

/**
 * Checks whether a basename is a valid history chunk filename.
 *
 * @param chunkName Basename of a history chunk file.
 * @returns true if it can be parsed as a history chunk name.
 * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026
 */
export function isHistoryChunkName(chunkName: string): boolean {
  return parseHistoryChunkName(chunkName) !== undefined;
}

/**
 * Builds the standard UTC history chunk name for a timestamp.
 *
 * @param timestamp Milliseconds since the Unix epoch.
 * @returns "history_YYYY_MM.txt" in UTC.
 * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026
 */
export function buildHistoryChunkName(timestamp: number): string {
  const date = new Date(timestamp);
  const month = (date.getUTCMonth() + 1).toString().padStart(2, '0');
  return `history_${date.getUTCFullYear()}_${month}.txt`;
}
