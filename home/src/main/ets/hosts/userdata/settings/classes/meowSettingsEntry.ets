import lazy { decodeStringArray, decodeStringPairs, encodeStringArray, encodeStringPairs, escapeForJson } from "../scripts/valueFormat";

export enum meowSettingsEntryType {
  UNDEFINED = '',
  NUMBER = 'NUMBER',
  STRING = 'STRING',
  BOOLEAN = 'BOOLEAN',
  STRING_ARRAY = 'STRING_ARRAY',
  STRING_ARRAY_PAIR = 'STRING_ARRAY_PAIR',
}

@ObservedV2
export class meowSettingsEntry {
  // Non volatile ↓ These are set by the system.
  key: string = '';
  type: meowSettingsEntryType = meowSettingsEntryType.UNDEFINED;
  // Volatile ↓
  @Trace value: number | string | boolean | string[] | string[][] | undefined = undefined;

  constructor(key: string, type: meowSettingsEntryType, value: string) {
    this.key = key;
    this.type = type;
    this.setValueFromString(value);
  }

  /**
   * Sets the value of the setting entry based on the provided string.
   * @param newValue The string representation of the value.
   * @param compareMode Use compare mode or not. If set true, then
   * @returns An array containing the key, old value, and new value (if changes are made).
   *
   * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026 (array/pair codec integration)
   */
  setValueFromString(newValue: string, compareMode: boolean = false) {
    let thisValue = '';
    let compareNewValue = '';
    if (compareMode) {
      thisValue = this.valueToString();
      compareNewValue = this.valueToCompareString(newValue);
      if (compareNewValue == thisValue) {
        // meow(`Skipped [${this.key}] - [${newValue}] because target is same as current.`, 'meowSettingsEntry][setValueFromString', meowLevel.INFO);
        return [this.key, thisValue];
      }
    }

    // Convert value according to the type value.
    switch (this.type) {
      case meowSettingsEntryType.NUMBER:
        this.value = Number(newValue);
        break;
      case meowSettingsEntryType.STRING:
        this.value = newValue;
        break;
      case meowSettingsEntryType.BOOLEAN:
        this.value = newValue === 'true';
        break;
      case meowSettingsEntryType.STRING_ARRAY:
        this.value = decodeStringArray(newValue);
        // console.warn(`${this.key}, ${this.type}, ${this.value}`);
        break;
      case meowSettingsEntryType.STRING_ARRAY_PAIR:
        this.value = decodeStringPairs(newValue);
        break;
      default:
        this.value = undefined;
    }
    
    // meow(`[${this.key}]: [${thisValue}] → [${compareNewValue}]`, 'meowSettingsEntry][setValueFromString', meowLevel.WARN);
    return [this.key, thisValue, compareNewValue];
  }

  /**
   * Converts the value to a line to be placed as an element in a key:value file.
   * @returns The line element.
   */
  toString(): string {
    return `    "${this.key}": "${this.valueToString()}"`;
  }

  /**
   * Encodes an incoming raw settings value into the same JSON-escaped form
   * produced by valueToString(). Used by compare mode so quotes, backslashes,
   * tabs, and array normalization do not produce false change reports.
   *
   * @param newValue The raw value from the settings JSON.
   * @returns The canonical encoded fragment for comparison.
   * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026
   */
  private valueToCompareString(newValue: string): string {
    switch (this.type) {
      case meowSettingsEntryType.NUMBER:
        return Number(newValue).toString() || '0';
      case meowSettingsEntryType.STRING:
        return escapeForJson(newValue);
      case meowSettingsEntryType.BOOLEAN:
        return (newValue === 'true').toString();
      case meowSettingsEntryType.STRING_ARRAY:
        return encodeStringArray(decodeStringArray(newValue));
      case meowSettingsEntryType.STRING_ARRAY_PAIR:
        return encodeStringPairs(decodeStringPairs(newValue));
      default:
        return '';
    }
  }

  /**
   * Converts the value to a string.
   * @returns The string representation in JSON compatible style of the value. Returns empty if the value is undefined.
   *
   * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026 (array/pair codec integration)
   */
  private valueToString() {
    if (this.value === undefined) {
      return '';
    }
    switch (this.type) {
      case meowSettingsEntryType.NUMBER:
        return this.value?.toString() || '0';
      case meowSettingsEntryType.STRING:
        return escapeForJson(this.value?.toString());
      case meowSettingsEntryType.BOOLEAN:
        return this.value?.toString() || 'false';
      case meowSettingsEntryType.STRING_ARRAY:
        return encodeStringArray(this.value as string[]);
      case meowSettingsEntryType.STRING_ARRAY_PAIR:
        return encodeStringPairs(this.value as string[][]);
      default:
        return '';
    }
  }
}
