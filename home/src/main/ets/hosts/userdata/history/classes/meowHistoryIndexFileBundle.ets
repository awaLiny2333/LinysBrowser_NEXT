/**
 * A bundle that holds index information ([index] & [data]) and provide query functions.
 * Takes in indexFilePath and dataFilePath for [index] & [data] information.
 *
 * [index] contains all keys and the positions and lengths in the data file of their corresponding timestamps.
 * [data] contains all timestamps. They are filled linearly with no space between, one by one.
 * Each timestamp takes 8 bytes of space (64 bit numbers for timestamps in milliseconds in TS).
 *
 * [data] at dataFilePath is not loaded to the bundle,
 * but its segments are requested to be read from disk in each request of query.
 * This saves memory, i guess, if the data file is really large.
 *
 * The text index format is owned by scripts/indexFormat.ets. Its decoder accepts
 * both the standard newline-terminated format and legacy files whose final
 * field ends at EOF, so existing indexes stay readable without a rebuild.
 */

import lazy { meow, meowLevel } from "../../../../catstypicalframework/utils/catsLogger";
import lazy { readArrayBufferConcurrent } from "../../../../catstypicalframework/utils/storage";
import { parseHistoryIndexEntries } from "../scripts/indexFormat";
import { collections, fastbuffer } from "@kit.ArkTS";

@Sendable
export class meowHistoryIndexFileBundle {
  indexFilePath: string; // for example "/data/storage/el2/base/haps/entry/files/history-index/history_2026_03.txt.index"
  dataFilePath: string; // for example "/data/storage/el2/base/haps/entry/files/history-index/history_2026_03.txt.data"
  indexKeyHeaders: collections.Map<string, meowHistoryIndexHeader> = new collections.Map<string, meowHistoryIndexHeader>(); // Generated in this.init().
  ready: boolean = false;

  constructor(indexFilePath: string, dataFilePath: string) {
    this.indexFilePath = indexFilePath;
    this.dataFilePath = dataFilePath;
  }

  /**
   * Reads the index file and generate the map of keys to index data positins.
   *
   * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026 (shared codec parsing; previous parser optimized by ChatGLM @ Apr 6 2026)
   */
  async init() {
    this.ready = false;
    try {
      this.indexKeyHeaders.clear();
    } catch (e) {
      meow(`Failed to clear index headers for ${this.indexFilePath}: ${e}`, 'meowHistoryIndexFileBundle', meowLevel.ERROR);
      return;
    }

    // Read the index file.
    const indexFileBundle = await readArrayBufferConcurrent(this.indexFilePath);
    if (!indexFileBundle) {
      meow(`Failed to read index file ${this.indexFilePath}`, 'meowHistoryIndexFileBundle', meowLevel.ERROR);
      return;
    }

    // Read and parse.
    try {
      const text = fastbuffer.from(indexFileBundle).toString();
      const parsed = parseHistoryIndexEntries(text);
      if (!parsed.complete) {
        meow(`Malformed or truncated index file ${this.indexFilePath}; parsing incomplete.`, 'meowHistoryIndexFileBundle', meowLevel.ERROR);
        return;
      }

      for (let i = 0; i < parsed.entries.length; i++) {
        const entry = parsed.entries[i];
        this.indexKeyHeaders.set(entry.key, new meowHistoryIndexHeader(entry.positionStart, entry.length));
      }

      this.ready = true;
    } catch (e) {
      meow(`Failed to parse index file ${this.indexFilePath}: ${e}`, 'meowHistoryIndexFileBundle', meowLevel.ERROR);
      try {
        this.indexKeyHeaders.clear();
      } catch (e) {
        meow(`Failed to this.indexKeyHeaders.clear(); ${e}`, 'meowHistoryIndexFileBundle', meowLevel.ERROR);
      }
    }
  }

  /**
   * Checks if a key exists in the index file.
   * @param key The SINGLE token key to check.
   * @returns The array of timestamps indexed, undefined if ran into an error.
   */
  async getEntriesForKey(key: string) {
    if (!this.ready) {
      meow(`Index file ${this.indexFilePath} is not ready yet.`, 'meowHistoryIndexFileBundle', meowLevel.ERROR);
      return undefined;
    }

    const startTime = Date.now();

    try {
      // Get the key header of the key.
      // The header remembers the positionStart and length of the indexed ids under this key.
      const header = this.indexKeyHeaders.get(key);
      if (!header) {
        // meow(`Header for key ${key} not found in index file ${this.indexFilePath}.`, 'meowHistoryIndexFileBundle', meowLevel.WARN);
        return [];
      }

      // Precisely read the index segment from disk.
      const segmentStart = header.positionStart * Float64Array.BYTES_PER_ELEMENT;
      const segmentLength = header.length * Float64Array.BYTES_PER_ELEMENT;
      const timestampsSegment = await readArrayBufferConcurrent(this.dataFilePath, segmentStart, segmentLength);
      if (!timestampsSegment) {
        meow(`Failed to read data file ${this.dataFilePath}, start: ${segmentStart}, length: ${segmentLength}`, 'meowHistoryIndexFileBundle', meowLevel.ERROR);
        return undefined;
      }

      // Process arrayBuffer into readable number[].
      const timestampsArray = Array.from(new Float64Array(timestampsSegment));
      meow(`Read data file ${this.dataFilePath} and got numberArray for key [${key}], length is ${timestampsArray.length} (${Date.now() - startTime} ms)`, 'meowHistoryIndexFileBundle', meowLevel.INFO);
      return timestampsArray;

    } catch (e) {
      meow(`Failed to get key ${key} in index file ${this.indexFilePath}: ${e}`, 'meowHistoryIndexFileBundle', meowLevel.ERROR);
      return undefined;
    }
  }
}

@Sendable
class meowHistoryIndexHeader {
  positionStart: number;
  length: number;

  /**
   * The constructor of meowHistoryIndexHeader.
   * @param positions The positions of the index.
   * @param length The length of the indexed ids under this key.
   */
  constructor(positionStart: number, length: number) {
    this.positionStart = positionStart;
    this.length = length;
  }
}
