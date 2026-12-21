import lazy { meow, meowLevel } from "../../../../catstypicalframework/utils/catsLogger";

/**
 * The global dialog manager that records dialogs.
 *
 * Works together with MeowPlaceForDialogs, the one and only component that holds global dialogs at one place.
 * MeowPlaceForDialogs monitors property lastRequest of this class and reacts when there is a new request of a dialog.
 *
 * Web-originated dialogs (alert, confirm, prompt, SSL, permissions, geolocation,
 * screen capture, HTTP authentication) do not use this manager: they must call
 * the ArkWeb callback of an active event and are queued per window by
 * meowWebDialogManager instead.
 *
 * ALL GLOBAL DIALOGS SHOULD BE SUMMONED THROUGH requestDialog()!!
 *
 * @see entry/src/main/ets/components/parts/MeowPlaceForDialogs.ets
 * @see entry/src/main/ets/hosts/env/scripts/dialog.ets
 */
@ObservedV2
export class meowDialogManager {
  private openedDialogs: CustomDialogController[] = [];
  @Trace lastRequest: openDialogRequest | undefined;

  /**
   * Request an opening of a dialog. ONLY Expected to be called by function requestDialog defined below.
   * @param req The request.
   */
  requestOpen(req: openDialogRequest) {
    if (req.ignoreOpened || this.isEmpty()) {
      this.lastRequest = req;
    }
  }

  /**
   * Checks if the dialog manager is empty.
   * @returns True if the dialog manager is empty.
   */
  isEmpty() {
    return this.openedDialogs.length == 0;
  }

  /**
   * Records an opening of a dialog. ONLY Expected to be called by WoofUniFrame.
   * @param dialog The dialog controller.
   * @param label The label of the dialog.
   */
  registerOpenDialog(dialog: CustomDialogController, label: string = '') {
    this.openedDialogs.push(dialog);
    meow(`Dialog opened: [${label}]`, 'meowDialogManager', meowLevel.INFO);
  }

  /**
   * Records a closing of a dialog. ONLY Expected to be called by WoofUniFrame.
   * @param dialog The dialog controller.
   * @param label The label of the dialog.
   */
  registerCloseDialog(dialog: CustomDialogController, label: ResourceStr = '') {
    const index = this.openedDialogs.indexOf(dialog);
    if (index > -1) {
      this.openedDialogs.splice(index, 1);
      meow(`Dialog closed: [${label}]`, 'meowDialogManager', meowLevel.INFO);
    }
  }

  /**
   * Requests a closing of the top dialog.
   */
  requestCloseTop() {
    if (this.isEmpty()) {
      return;
    }
    this.openedDialogs[this.openedDialogs.length - 1].close();
  }

  /**
   * Closes all dialogs.
   */
  closeAll() {
    for (const controller of this.openedDialogs) {
      controller.close();
    }
  }
}

/**
 * Types of dialogs
 */
export enum openDialogRequestType {
  ERROR_PROMPT = 'ERROR_PROMPT',
  DEV = 'DEV',
  SETTINGS = 'SETTINGS',
  COLOR_PICKER = 'COLOR_PICKER',
  BOOKMARKS = 'BOOKMARKS',
  BOOKMARKS_PICKER = 'BOOKMARKS_PICKER',
  HOMEPAGE = 'HOMEPAGE',
  ADBLOCKER = 'ADBLOCKER',
  ADBLOCKER_RULES = 'ADBLOCKER_RULES',
  WEB_IMAGES = 'WEB_IMAGES',
  WEB_JAVASCRIPTS = 'WEB_JAVASCRIPTS',
  DARK = 'DARK',
  KEY_SHORTCUTS = 'KEY_SHORTCUTS',
  KEY_SHORTCUTS_PICKER = 'KEY_SHORTCUTS_PICKER',
  BUTTONS = 'BUTTONS',
  HISTORY = 'HISTORY',
  COOKIES = 'COOKIES',
  FAULTLOGS = 'FAULTLOGS',
  UPDATES = 'UPDATES',
  CREDITS = 'CREDITS',
  QUICK_UA = 'QUICK_UA',
  QUICK_SE = 'QUICK_SE',
  QR = 'QR',
  DOWNLOADS = 'DOWNLOADS',
  DOWNLOAD_ASK = 'DOWNLOAD_ASK',
  SCRATCHING_BOARD = 'SCRATCHING_BOARD',
  JUMP = 'JUMP',
  ALERT = 'ALERT',
  PROMPT = 'PROMPT',
  CONFIRM = 'CONFIRM',
  SSL_ERROR = 'SSL_ERROR',
  PROTECTED_RESOURCES = 'PROTECTED_RESOURCES',
  SCREEN_CAPTURE = 'SCREEN_CAPTURE',
  WEB_GEOLOCATION = 'WEB_GEOLOCATION',
  HTTP_AUTH = 'HTTP_AUTH',
  ZONES = 'ZONES',
  PIN_SHORTCUT = 'PIN_SHORTCUT',
  WEB_STORAGE = 'WEB_STORAGE',
  SCAN = 'SCAN',
  PERMISSIONS_MANAGE = 'PERMISSIONS_MANAGE'
}

// This should be carefully maintained each time we mess around with dialogs!!
const OPEN_DIALOG_REQUEST_TYPE_VALUES = [
  'ERROR_PROMPT', 'DEV', 'SETTINGS', 'COLOR_PICKER',
  'BOOKMARKS', 'BOOKMARKS_PICKER', 'HOMEPAGE', 'ADBLOCKER',
  'ADBLOCKER_RULES', 'WEB_IMAGES', 'WEB_JAVASCRIPTS', 'DARK',
  'KEY_SHORTCUTS', 'KEY_SHORTCUTS_PICKER', 'BUTTONS', 'HISTORY',
  'COOKIES', 'FAULTLOGS', 'UPDATES', 'CREDITS', 'QUICK_UA',
  'QUICK_SE', 'QR', 'DOWNLOADS', 'DOWNLOAD_ASK', 'SCRATCHING_BOARD',
  'JUMP', 'ZONES', 'PIN_SHORTCUT',
  'WEB_STORAGE', 'SCAN', 'PERMISSIONS_MANAGE'
];
// ALERT, CONFIRM, PROMPT, SSL_ERROR, PROTECTED_RESOURCES, SCREEN_CAPTURE,
// WEB_GEOLOCATION and HTTP_AUTH are intentionally absent: they need a live
// Web event and are queued by meowWebDialogManager instead of the global system.

/**
 * Checks if a string value is a dialog request type (openDialogRequestType).
 * @param value The string.
 * @returns True or false.
 */
export function isOpenDialogType(value: string): boolean {
  return OPEN_DIALOG_REQUEST_TYPE_VALUES.includes(value);
}

/**
 * Request of opening a dialog.
 *
 * Would using an interface be of the same effect as using a class? *Thinking*
 */
@ObservedV2
export class openDialogRequest {
  @Trace target: openDialogRequestType;
  @Trace time: number;
  @Trace param: string | number | boolean | object;
  @Trace ignoreOpened: boolean;

  constructor(target: openDialogRequestType, param: string | number | boolean | object = '', ignoreOpened: boolean = false) {
    this.target = target;
    this.time = Date.now();
    this.param = param;
    this.ignoreOpened = ignoreOpened;
  }
}
