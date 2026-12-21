import { common } from "@kit.AbilityKit";
import lazy { fastbuffer, util } from "@kit.ArkTS";
import { AppStorageV2, UIContext } from "@kit.ArkUI";
import { webview } from "@kit.ArkWeb";
import lazy { certificateManager, certificateManagerDialog } from "@kit.DeviceCertificateKit";
import lazy { image } from "@kit.ImageKit";
import lazy { scanBarcode } from "@kit.ScanKit";
import lazy { meow, meowLevel } from "../../../../catstypicalframework/utils/catsLogger";
import { requestUserPermission, requestUserPermissionFromProtectedResourceTypes } from "../../../../catstypicalframework/utils/permission";
import lazy { icoArrayBufferToPixelMap } from "../../../../catstypicalframework/utils/resource";
import lazy { addUnitsToSize, downloadFileHttp, packToFileFromPixelMap, readArrayBuffer, saveHybridSafe, unlinkFile } from "../../../../catstypicalframework/utils/storage";
import lazy { domainOf, originOf } from "../../../../catstypicalframework/utils/url";
import lazy { WebPermissionOption } from "../../../../components/constants";
import lazy { defaultAnimation } from "../../../../components/settings";
import lazy { openDialogRequestType } from "../../../system/dialogs/classes/meowDialogManager";
import lazy { requestDialog } from "../../../system/dialogs/scripts/dialog";
import lazy { meowUiFullscreenStatus, meowUiHost } from "../../../system/windows/classes/meowUiHost";
import lazy { globalMessage, meowAppMessageType } from "../../../system/windows/scripts/messaging";
import lazy { meowHistorian } from "../../../userdata/history/classes/meowHistorian";
import lazy { meowHistoryEntry } from "../../../userdata/history/classes/meowHistoryEntry";
import lazy { getMyDawn } from "../../downloads/scripts/helper";
import lazy { disableImages, disableJS, forceDark, viewableSchemes } from "../scripts/helpers";
import lazy { applyUserAgentClientHints } from "../scripts/userAgents";
import lazy { classifyProtectedResources, denyProtectedResourceRequest, getWebExtraPoliciesFor, readWebExtraPoliciesSettings, readWebProtectedResourcesSettings, rememberProtectedResource } from "../scripts/permissions";
import lazy { getCurrentAppUserAgent, intelligentTrackingPrevention, recordNewHistoryFromSettings, useAdBlock, userAgent4Slim, userAgent4SlimEnabled, userAgentRuleList, userHomeUrl, userNewTabUrl } from "../settings";
import lazy { TabNodeController } from "./WebNode";
interface getZoomLevelResult {
  code: string,
  message: string,
  zoomLevel: number;
}

@ObservedV2
export class meowTabInfo {
  @Trace myUi: meowUiHost; // NOTE: Should be updated once this tab is sent to other window!
  @Trace controller: WebviewController | undefined;
  @Trace node: TabNodeController | undefined;
  // Web States
  webStateId: string;
  @Trace restoringWebState: boolean = false; // Will be initially set true if this tab needs restoration.
  sleepPending: boolean = false; // True only while requestSleep() is saving/tearing down; completed sleep is represented by controller/node being undefined.
  @Trace wsBackupReqTmId: number | undefined;
  // UI info
  @Trace endOfLoadTimestamp: number = Number.MAX_VALUE; // Requests to save history / webstate after this time should be rejected.
  @Trace title: string | undefined;
  @Trace url: string | undefined = userNewTabUrl();
  @Trace domain: string | undefined; // Updated with url.
  @Trace uaInTheory: string = getCurrentAppUserAgent();
  @Trace progress: number = -1; // -1 for not loading, other positive values from 0 ~ 100 is the progress for loading.
  @Trace canBack: boolean = false;
  @Trace canForw: boolean = false;
  @Trace zoomLevel: number = 100; // This is only a record of status, changing this won't trigger any action.
  // Popup
  @Trace showingPopup: boolean = false;
  @Trace popupController: WebviewController | undefined;
  @Trace popupUrl: string = '';
  @Trace popupTitle: string = '';
  // Web settings
  @Trace forceDark: boolean = true;
  @Trace xJS: boolean = false;
  @Trace xImage: boolean = false;
  @Trace lockedOverrideUA: string | undefined; // The UA with highest priority.
  @Trace inHostUA: boolean = false; // Secont priority.
  @Trace inSlimUA: boolean = false; // Third priority.
  // Protected resources
  allowedProtectedResources: string[] = [];
  autoDenyProtectedResources: string[] = [];
  // Extra policies
  sslPolicy: WebPermissionOption = WebPermissionOption.ASK_EACH_TIME;
  geolocationPolicy: WebPermissionOption = WebPermissionOption.ASK_EACH_TIME;
  screenCapturePolicy: WebPermissionOption = WebPermissionOption.ASK_EACH_TIME;
  // History
  @Trace saveHistoryTimeoutId: number | undefined;
  lastSavedHistoryEntries: meowHistoryEntry[] = [];
  // Search in page
  @Trace inputSearchKey: string = '';
  @Trace searchedSearchKey: string = '';
  @Trace isSearching: boolean = false;
  @Trace searchIsDone: boolean = true;
  @Trace currentSearchResultIdx: number = -1;
  @Trace searchResultCount: number = 0;
  // Context menu UI
  @Trace offsetX: number = 0;
  @Trace offsetY: number = 0;
  @Trace showMenu: boolean = false;
  // Context menu data
  contextMenuResult: WebContextMenuResult | undefined;
  @Trace linkUrl: string = '';
  @Trace sourceUrl: string = '';
  @Trace unfilteredUrl: string = '';
  @Trace selectedText: string = '';
  @Trace isEditable: boolean = false;
  // Context menu image
  @Trace hasImage: boolean = false;
  @Trace imageUriOrData: string = '';
  @Trace imageArrayBuffer: ArrayBuffer | undefined;
  @Trace imagePixelMap: image.PixelMap | undefined;
  @Trace imageFilename: string = '';
  @Trace imagePath: string = '';
  @Trace imageInfo: image.ImageInfo | undefined;
  @Trace imageQrResults: scanBarcode.ScanResult[] | undefined;
  // Fav icon
  @Trace fetchingShortcutIcon: boolean = false;

  constructor(myUi: meowUiHost, controller?: WebviewController) {
    this.myUi = myUi;
    // this.inSlimUA = !this.myUi.myLayout.wideMode;
    this.webStateId = this.refreshWebStateId();
    this.controller = controller;
  }

  // Statuses / getters

  get isLoading() {
    return this.progress != -1;
  }

  get isActive() {
    return this.node != undefined;
  }

  get oneLineDesc() {
    return `${this.title || 'Meow'}｜${this.domain}｜${this.myUi.windowAlias}`;
  }

  /**
   * Uses a JavaScript run to get the REAL navigator.userAgent from the tab.
   * @returns The UA string.
   */
  async myUa() {
    let ua = '';
    try {
      const raw = await this.controller?.runJavaScript('navigator.userAgent');
      // raw 形如:  "Mozilla/5.0 ..."
      ua = JSON.parse(raw || ''); // Parse and get real string.
    } catch (e) {
      meow(`runJavaScript failed: ${e}`, 'meowTabInfo][myUa', meowLevel.ERROR);
      ua = '';
    }
    meow(`User agent is [${ua}]!`, 'meowTabInfo][myUa', meowLevel.WARN);
    return ua;
  }

  /**
   * Resolve a shortcut icon file path for this tab, with layered fallback.
   *
   * Layer 1 — the page's declared favicon (via getFavicon()).
   * Layer 2 — the well-known /favicon.ico at the page's origin.
   * Layer 3 — the App's own startIcon as last-resort fallback.
   *
   * @param context The UIAbilityContext for temp-file writes.
   * @returns The file-system path to a usable icon, or undefined if all layers fail.
   */
  async pathOfShortcutIcon(context: Context): Promise<string | undefined> {
    this.fetchingShortcutIcon = true;
    const tempDir = context.tempDir;
    const targetPath = `${tempDir}/shortcut_${util.generateRandomUUID()}.png`;

    // ── Layer 1: declared favicon ──
    let imgPixelMap: image.PixelMap | undefined;
    try {
      imgPixelMap = this.controller?.getFavicon();
    } catch (e) {
      meow(`favPm = this.controller?.getFavicon(); failed: ${e}`, 'resolveShortcutIcon', meowLevel.WARN);
    }
    if (imgPixelMap) {
      const p = await packToFileFromPixelMap(imgPixelMap, targetPath);
      if (p) {
        meow(`Shortcut icon resolved via getFavicon() → ${p}`, 'resolveShortcutIcon');
        this.fetchingShortcutIcon = false;
        return p;
      }
    }

    // ── Layer 2: /favicon.ico ──
    if (this.domain) {
      const icoUrl = `https://${this.domain}/favicon.ico`;
      const buf = await downloadFileHttp(icoUrl);
      if (buf && buf.byteLength > 0) {
        imgPixelMap = await icoArrayBufferToPixelMap(buf);
        if (imgPixelMap) {
          const p = await packToFileFromPixelMap(imgPixelMap, targetPath);
          imgPixelMap.release();
          if (p) {
            meow(`Shortcut icon resolved via const buf = await downloadFileHttp(icoUrl); → ${p}`, 'resolveShortcutIcon');
            this.fetchingShortcutIcon = false;
            return p;
          }
        }
      }
    }

    // ── Layer 3: App's own startIcon ──
    let drawableDesc: DrawableDescriptor | undefined;
    try {
      drawableDesc = (context as common.UIAbilityContext).resourceManager.getDrawableDescriptor($r('app.media.startIcon').id);
    } catch (e) {
      meow(`Layer-3 startIcon fallback failed: ${e}`, 'resolveShortcutIcon', meowLevel.ERROR);
    }
    if (drawableDesc) {
      try {
        imgPixelMap = drawableDesc.getPixelMap();
        const p = await packToFileFromPixelMap(imgPixelMap, targetPath);
        imgPixelMap.release();
        if (p) {
          meow(`Shortcut icon resolved via ctx.resourceManager.getDrawableDescriptor($r('app.media.startIcon').id); → ${p}`, 'resolveShortcutIcon');
          this.fetchingShortcutIcon = false;
          return p;
        }
      } catch (e) {
        meow(`Layer-3 startIcon fallback failed @ getPixelMap: ${e}`, 'resolveShortcutIcon', meowLevel.ERROR);
      }
    }

    // Give up.
    this.fetchingShortcutIcon = false;
    return undefined;
  }

  // LIFE CYCLES

  /**
   * Called when the tab is being closed.
   */
  onClose() {
    this.myUi.myWebDialog.cancelForTab(this);
    clearTimeout(this.saveHistoryTimeoutId);
    clearTimeout(this.wsBackupReqTmId);
    this.deleteWebState();

    // Destroy the web node.
    if (this.isActive) {
      this.requestDestroyNode();
    }
  }

  /**
   * Request the web to destroy itself (Majorly its nodes).
   */
  requestDestroyNode() {
    this.node?.detachWeb();
    this.node?.dispose();
  }

  /**
   * Called be the receipient window's meowTabsBunch.
   * Includes some final stage preparations, before this.myUi is changed.
   */
  aboutToBeReceived() {
    clearTimeout(this.saveHistoryTimeoutId);
    clearTimeout(this.wsBackupReqTmId);
    this.deleteWebState();

    // ↓ Modified from closeTab() in meowTabsBunch.

    if (this.isActive) {
      this.node?.detachWeb();
      this.node?.rebuild();
    }

    if (this == this.myUi.myTabs.currentTab) {
      this.myUi.myTabs.currentTab = undefined;
    }

    // Now only one tab (The tab about to be dragged away)
    // So when it is dragged away, there won't be any left.
    // So clear the url field.
    if (this.myUi.myTabs.tabs.length == 1 && !this.myUi.addressBarFocused) {
      this.myUi.setAddressBarContent('', true, true);
    }
  }

  /**
   * Request this tab to sleep. The temporary sleepPending flag covers the
   * asynchronous save/destroy window and is always cleared in finally.
   *
   * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026 (single sleepPending flag; exception-safe cleanup)
   */
  async requestSleep() {
    if (this.restoringWebState) {
      return;
    }
    if (!this.isActive) {
      return;
    }
    if (this.sleepPending) {
      return;
    }

    // Block address-bar reuse for the whole async sleep window, not only after
    // the controller has been destroyed.
    this.sleepPending = true;
    try {
      // Save current webstate
      await this.saveWebState('sleep');

      // Web dialogs that have not been handled must call their ArkWeb callbacks before the Web node is destroyed.
      this.myUi.myWebDialog.cancelForTab(this);

      clearTimeout(this.saveHistoryTimeoutId);
      clearTimeout(this.wsBackupReqTmId);
      this.requestDestroyNode();

      // setTimeout(() => {
      // animateToImmediately(defaultAnimation(), () => {
      this.saveHistoryTimeoutId = undefined;
      this.wsBackupReqTmId = undefined;

      // Clear objects.
      this.popupController = undefined;
      this.showingPopup = false;
      this.node = undefined;
      this.controller = undefined;

      // Mark
      this.restoringWebState = true;
      // });
      // }); // Use timeout to protect animation.
      // Give up animation in trade of safety.
    } catch (e) {
      meow(`Failed to put this tab to sleep: ${e}`, 'meowTabInfo][requestSleep', meowLevel.ERROR);
    } finally {
      this.sleepPending = false;
    }
  }

  // WEB STATES

  /**
   * Updates and also returns the new webstate id built based on current time.
   * @returns The ID.
   */
  refreshWebStateId() {
    this.webStateId = 'meow_' + Date.now().toString(16).padStart(16, '0');
    return this.webStateId;
  }

  /**
   * Tries to restore web state. Does nothing if no available state files exist.
   * @returns True if succeeded, false if failed.
   */
  async restoreWebState() {
    if (!this.restoringWebState) {
      return;
    }
    const statePath = `${this.myUi.myTabs.workingDir}/${this.webStateId}`;

    // Web state read fail, or too large. Load the URL (Give up history stack).
    const uaPath = `${this.myUi.myTabs.workingDir}/${this.webStateId}_ua`;
    const uaBuffer = await readArrayBuffer(uaPath);
    let ua: string | undefined;
    if (uaBuffer) {
      try {
        ua = fastbuffer.from(uaBuffer).toString(); // Set UA override
        this.overrideTabUA(ua);
      } catch (e) {
        meow(`Set initial UA failed: ${e}.`, 'meowTabInfo][restoreWebState', meowLevel.ERROR);
      }
    }

    // Read and restore web state.
    const arrayBuffer = await readArrayBuffer(statePath);
    if (arrayBuffer && arrayBuffer.byteLength < 512000) {
      const state = new Uint8Array(arrayBuffer);
      try {
        this.controller?.restoreWebState(state);
        meow(`this.controller?.restoreWebState(state) succeeded (${addUnitsToSize(arrayBuffer.byteLength)}).`, 'meowTabInfo][restoreWebState', meowLevel.WARN);
        return true;
      } catch (e) {
        meow(`this.controller?.restoreWebState(state) failed: ${e}.`, 'meowTabInfo][restoreWebState', meowLevel.ERROR);
      }
    }

    // Web state read fail, or too large. Load the URL (Give up history stack).
    const urlPath = `${this.myUi.myTabs.workingDir}/${this.webStateId}_url`;
    const urlBuffer = await readArrayBuffer(urlPath);
    if (urlBuffer) {
      try {
        this.url = fastbuffer.from(urlBuffer).toString();
        this.domain = domainOf(this.url);
        this.controller?.loadUrl(this.url);
        return true;
      } catch (e) {
        meow(`this.url = fastbuffer.from(urlBuffer).toString(); failed: ${e}.`, 'meowTabInfo][restoreWebState', meowLevel.ERROR);
      }
    }

    return false;
  }

  /**
   * Updates web state and save them to disk.
   * @returns True if succeeded, false if failed.
   */
  async saveWebState(sourceInfo: string = 'x') {
    if (!this.isActive) return false;
    if (this.restoringWebState) return false;

    const startTime = Date.now();

    let state: Uint8Array = new Uint8Array();
    const label = this.title || '';
    const url = this.url || '';
    if (this.controller && (url != '' || this.canBack || this.canForw)) {
      try {
        state = this.controller.serializeWebState();
      } catch (e) {
        meow(`this.controller?.serializeWebState() failed: ${e}. Put a new Uint8Array().`, `meowTabInfo][saveWebState][${sourceInfo}`, meowLevel.ERROR);
      }
    }

    const wDir = this.myUi.myTabs.workingDir;
    const statePath = `${wDir}/${this.webStateId}`;
    const labelPath = `${wDir}/${this.webStateId}_label`;
    const urlPath = `${wDir}/${this.webStateId}_url`;
    const uaPath = `${wDir}/${this.webStateId}_ua`;

    // NOTE: Notice that labelPath and urlPath both ends with letter 'l'!

    let tasks = [
      saveHybridSafe(statePath, state.buffer, true),
      saveHybridSafe(labelPath, label, true),
      saveHybridSafe(urlPath, url, true),
    ];
    if (this.lockedOverrideUA == undefined) {
      // Remove UA from disk (if exist)
      tasks.push(unlinkFile(uaPath));
    } else {
      // Override UA set
      tasks.push(saveHybridSafe(uaPath, this.lockedOverrideUA, true));
    }
    await Promise.all(tasks);

    meow(`Saved webstate to disk:       [${label}](${url}) (${Date.now() - startTime} ms)`, `meowTabInfo][saveWebState][${sourceInfo}`, meowLevel.WARN);
    return true;
  }

  /**
   * Deletes web state and related files.
   * @returns True if succeeded, false if failed.
   */
  async deleteWebState() {
    const wDir = this.myUi.myTabs.workingDir;
    const statePath = `${wDir}/${this.webStateId}`;
    const labelPath = `${wDir}/${this.webStateId}_label`;
    const urlPath = `${wDir}/${this.webStateId}_url`;
    const uaPath = `${wDir}/${this.webStateId}_ua`;

    await Promise.all([
      unlinkFile(statePath),
      unlinkFile(labelPath),
      unlinkFile(urlPath),
      unlinkFile(uaPath)
    ]);
    return true;
  }

  // Events

  /**
   * BackupReq refers to the request to save webstates for a new loading page.
   * This is like a backup strategy, as in extreme cases, the web may fail to load and fail to trigger any onProgressChange events.
   */
  putBackupReq() {
    clearTimeout(this.wsBackupReqTmId);
    this.wsBackupReqTmId = setTimeout(() => {
      this.saveWebState('B').then(() => {
        this.wsBackupReqTmId = undefined;
      });
    }, 1500);
    const logTag = `meowTabInfo][putBackupReq][${this.wsBackupReqTmId}`;
    meow('WebState >', logTag, meowLevel.WARN);
    meow(`Request for backup WebState saving in ${1500} ms.`, logTag, meowLevel.WARN);
  }

  clearBackupReq(sourceInfo: string) {
    if (this.wsBackupReqTmId) {
      meow(`Cleared save webstate req.`, `meowTabInfo][clearBackupReq][${sourceInfo}][${this.wsBackupReqTmId}`);
      clearTimeout(this.wsBackupReqTmId);
      this.wsBackupReqTmId = undefined;
    }
  }

  /**
   * Updates the slim state and use the slim UA if possible.
   */
  updateSlimOrHostUA() {
    // Do nothing if the tab is already set an override UA.
    if (this.lockedOverrideUA != undefined) {
      this.inSlimUA = false;
      return;
    }

    // Set rule based UA if domain is in the specific rules.
    const rules = userAgentRuleList(); // [[domain, ua], [domain, ua], ...]
    let matchedRuleUA: string | undefined = undefined;
    for (const r of rules) {
      if (r[0] == this.domain) {
        matchedRuleUA = r[1];
        this.deSlim(matchedRuleUA);
        this.inHostUA = true;
        return;
      }
    }
    this.inHostUA = false;

    // Feature not enabled.
    if (!userAgent4SlimEnabled()) {
      this.deSlim();
      return;
    }

    // Change UA according to slim UA.
    if (this.myUi.myLayout.wideMode) {
      this.deSlim();
    } else {
      this.enSlim();
    }
  }

  /**
   * Exit SLIM mode and use the default UA.
   */
  private deSlim(targetUA?: string) {
    const ua = targetUA !== undefined ? targetUA : getCurrentAppUserAgent();
    this.inSlimUA = false;
    meow(`deSLIM! set UA to [${ua}]`, 'updateSlimUA', meowLevel.WARN);
    try {
      this.controller?.setCustomUserAgent(ua);
      this.uaInTheory = ua;
    } catch (e) {
      meow(`deSLIM Failed: ${e}`, 'updateSlimUA', meowLevel.ERROR);
    }
    applyUserAgentClientHints(this.controller);
  }

  /**
   * Enter SLIM mode and use the specific UA.
   */
  private enSlim() {
    const ua4s = userAgent4Slim();
    this.inSlimUA = true;
    meow(`enSLIM! set UA to [${ua4s}]`, 'updateSlimUA', meowLevel.WARN);
    try {
      this.controller?.setCustomUserAgent(ua4s);
      this.uaInTheory = ua4s;
    } catch (e) {
      meow(`enSLIM Error setting slim UA: ${e}`, 'updateSlimUA', meowLevel.ERROR);
    }
    applyUserAgentClientHints(this.controller);
  }

  getUrlTitleFromController() {
    try {
      const title = this.controller?.getTitle() || '';
      const url = this.controller?.getUrl() || '';
      const urlOld = this.url;
      // Filter blank page.
      if (url.startsWith('resource://')) {
        this.url = '';
        this.title = '';
      } else {
        this.url = url;
        this.title = title;
      }
      if (this.url != urlOld) {
        this.domain = domainOf(this.url);
      }
    } catch (e) {
      meow(`this.controller?.getTitle() failed: ${e}`, `meowTabInfo][getUrlTitleFromController`, meowLevel.ERROR);
    }
  }

  onPageBegin() {
    // Do things.

    // this.webScale = 100;
    this.progress = 0;
    this.endOfLoadTimestamp = Number.MAX_VALUE; // then later truely set by onPageEndLoadFinished

    // Update addressbar overlay
    this.myUi.requestShowAddressBarOverlay();

    // Web states.
    // This request here is more of a fallback / backup,
    // as some reaaally slow sites may not cause enough onProgress very quickly.
    // And in normal cases, this exact request is going to be cleared
    // by following requests triggered by onProgress and / or onPageEnd.
    if (!this.restoringWebState) {
      this.putBackupReq();
    }

    // Initial settings
    this.getUrlTitleFromController();

    // Update UA & settings
    this.updateSlimOrHostUA();
    this.updateWebSettings();
  }

  /**
   * Called on both onPageEnd and onLoadFinished.
   */
  onPageEndLoadFinished() {
    this.endOfLoadTimestamp = Date.now() + 5000; // Extend a few seconds.

    // Set the fake last saved history, so that won't punch duplicated histories.
    if (this.restoringWebState) {
      this.lastSavedHistoryEntries = [new meowHistoryEntry(this.title || '', this.url || '', Date.now())];
    }

    // Final update settings
    this.getUrlTitleFromController();
    this.updateWebSettings();
    this.reloadWebPermissionSettings(this.domain, this.url);

    // Save history & web state
    this.tryPunchHistoryWebState(500, 'theEnd?');

    // This method would be called twice on both onPageEnd and onLoadFinished.
    // So we need a minimal timeout to delay the setting of this.restoringWebState,
    // So that both of the calls to punch history and webstate would be rejected.
    setTimeout(() => {
      this.restoringWebState = false;
    });
  }

  onTitle() {
    try {
      this.getUrlTitleFromController();
      this.syncUrlUI();

      // Save history & web state, majorly to update the title in history and the label of webstate.
      if (Date.now() < this.endOfLoadTimestamp) {
        this.tryPunchHistoryWebState(500, 'onTitle');
      }
    } catch (e) {
      meow(`this.controller?.getTitle() failed: ${e}`, `meowTabInfo][onTitle`, meowLevel.ERROR);
    }
  }

  /**
   * Fetches url and title from controller and syncs it to the UI.
   * Also calls to save web state and history.
   */
  onProgressChange() {
    try {
      const urlOld = this.url;
      const urlNew = this.controller?.getUrl();

      // No change.
      if (urlNew == urlOld) {
        return;
      }

      // Update Web Permissions. onProgressChange reloads them only when the
      // top-level domain changes; onPageEndLoadFinished reloads unconditionally.
      const domainOld = this.domain;
      this.getUrlTitleFromController(); // Update class attributes.
      const domainNew = this.domain;
      if (domainOld != domainNew) {
        this.reloadWebPermissionSettings(domainNew, urlNew);
      }

      // Update Settings
      this.updateWebSettings();
      this.updateSlimOrHostUA();

      // Update info & UI
      this.syncUrlUI();

      meow(`onProgressChange: [${this.title}](${this.url})`, `meowTabInfo][onProgressChange`);
    } catch (e) {
      meow(`this.url = this.controller?.getUrl(); failed: ${e}`, `meowTabInfo][onProgressChange`, meowLevel.ERROR);
    }
  }

  /**
   * Reloads the Protected Resources lists and Extra Policies from settings.
   * @param domainNew The current latest domain.
   * @param urlNew The current latest url.
   */
  reloadWebPermissionSettings(domainNew: string | undefined, urlNew: string | undefined) {
    meow(`Reload Web Permissions for [${domainNew}]...`, 'meowTabInfo][reloadWebPermissionSettings', meowLevel.WARN);
    // Reset Web Permissions
    this.allowedProtectedResources = [];
    this.autoDenyProtectedResources = [];
    readWebProtectedResourcesSettings(urlNew, this.allowedProtectedResources, this.autoDenyProtectedResources);
    const extraPolicies = readWebExtraPoliciesSettings(urlNew);
    this.sslPolicy = extraPolicies.sslPolicy;
    this.geolocationPolicy = extraPolicies.geolocationPolicy;
    this.screenCapturePolicy = extraPolicies.screenCapturePolicy;
  }

  /**
   * Try to punch a hole in the history tape!
   * Requests the meowHistorian to save a new history after a certain period of time.
   * Also requests a saving of web state!
   * @param timeout The timeout.
   * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026 (guard history completion on save result)
   */
  tryPunchHistoryWebState(timeout: number, sourceInfo: string) {
    if (this.restoringWebState) {
      meow(`Restoring web state, skipping history & webstate punch.`, 'meowTabInfo][tryPunchHistoryWebState');
      return;
    }

    this.clearBackupReq(sourceInfo);

    // Clear timeouts.
    if (this.saveHistoryTimeoutId) {
      clearTimeout(this.saveHistoryTimeoutId);
      this.saveHistoryTimeoutId = undefined;
    }

    // Punch history.
    this.saveHistoryTimeoutId = setTimeout(() => {
      const logTag = `meowTabInfo][tryPunchHistoryWebState][${this.saveHistoryTimeoutId}`;
      let newEntry = new meowHistoryEntry(this.title || '', this.url || '', Date.now());
      const myHistory = AppStorageV2.connect(meowHistorian)!;

      // Find if duplicate
      // Traverse lastSavedHistoryEntries and see if there is duplicate urls
      const duplicateUrlEntries: meowHistoryEntry[] = []; // Duplicate URL, different TITLEs.
      let exactDuplicateTimestamp: number | undefined = undefined;
      for (const entry of this.lastSavedHistoryEntries) {
        if (entry.url == newEntry.url) {
          if (entry.title == newEntry.title) {
            exactDuplicateTimestamp = entry.time;
          } else {
            duplicateUrlEntries.push(entry);
          }
        }
      }

      // If no EXACT DUPLICATE entries, and ok to record history.
      if (exactDuplicateTimestamp == undefined && this.url && recordNewHistoryFromSettings()) {
        myHistory.pushHistory(newEntry).then(async (saved) => {
          if (!saved) {
            return;
          }
          if (duplicateUrlEntries.length == 0) {
            // Completely NO DUPLICATE.
            // Is a completely NEW History.
            meow(`Punched History!   [${newEntry.title}](${newEntry.url})`, logTag, meowLevel.WARN);
          } else {
            // There exist some entries with duplicate URLs but different titles.
            // Update the Titles.
            await myHistory.deleteHistory(new Set(duplicateUrlEntries.map(entry => entry.time))); // TODO: find a quick way to update the old title.
            for (const entry of duplicateUrlEntries) {
              entry.title = newEntry.title;
            }
            meow(`Update title:      [${duplicateUrlEntries}] => [${newEntry.title}]`, logTag, meowLevel.WARN);
          }
          // Record in last saves.
          this.lastSavedHistoryEntries.push(newEntry);
          if (this.lastSavedHistoryEntries.length > 10) {
            this.lastSavedHistoryEntries.shift();
          }
          // Broadcast sync UI.
          globalMessage(meowAppMessageType.HISTORY_ADDED);
        }).catch((e: Error) => {
          meow(`Failed to update history state: ${e}`, logTag, meowLevel.ERROR);
        });
      } else {
        if (this.url && recordNewHistoryFromSettings()) {
          meow(`Rejected Duplicate.`, logTag);
        } else {
          meow(`Rejected empty URL or settings OFF.`, logTag);
        }
      }

      // WebState
      this.saveWebState(`${this.saveHistoryTimeoutId}`);
      this.saveHistoryTimeoutId = undefined;
    }, timeout);

    meow(`Punching: [${this.title}](${this.url}) in ${timeout} ms!`, `meowTabInfo][tryPunchHistoryWebState][${this.saveHistoryTimeoutId}][${sourceInfo}`);
  }

  /**
   * Sync the url of this tab to the address bar.
   * Also analyzes the new url and tries to shift to search keywords view (address bar) if possible.
   */
  syncUrlUI() {
    if (this.myUi.myTabs.currentTab != this) {
      return; // Not current tab.
    }

    // ENTER ME!

    // Update address bar
    if (!this.myUi.addressBarFocused) {
      const newUrl = this.url || '';
      if (this.myUi.addressBarContentMajor != newUrl) {
        this.myUi.setAddressBarContent(newUrl, true, true);
        this.myUi.tryAutoShift();
      }
    }

    // Update forward / backward
    try {
      this.canBack = this.controller?.accessBackward() || false;
      this.canForw = this.controller?.accessForward() || false;
    } catch (e) {
      meow(`this.controller?.accessBackward() / accessForward() failed: ${e}`, 'meowTabInfo][syncUrlUI', meowLevel.ERROR);
    }
  }

  /**
   * Updates the UI settings for the web.
   */
  updateWebSettings() {
    const oldForceDark = this.forceDark;
    const newForceDark = forceDark(this.url);
    if (oldForceDark != newForceDark) {
      this.forceDark = newForceDark;
      meow(`forceDark changed from [${oldForceDark}] to [${newForceDark}] for [${this.url}]!`, 'meowTabInfo][updateWebSettings');
    }

    const oldDisImage = this.xImage;
    const newDisImage = disableImages(this.url);
    if (oldDisImage != newDisImage) {
      this.xImage = newDisImage;
      meow(`xImage changed from [${oldDisImage}] to [${newDisImage}] for [${this.url}]!`, 'meowTabInfo][updateWebSettings');
    }

    const oldDisJS = this.xJS;
    const newDisJS = disableJS(this.url);
    if (oldDisJS != newDisJS) {
      this.xJS = newDisJS;
      meow(`xJS changed from [${oldDisJS}] to [${newDisJS}] for [${this.url}]!`, 'meowTabInfo][updateWebSettings');
    }

    this.updateWebZoomLevel();
  }

  /**
   * Updates the current web page zoom level using AIPageCommand, to this.zoomLevel.
   */
  async updateWebZoomLevel() {
    if (!this.controller) {
      return;
    }
    // Get current zoom level.
    try {
      await this.controller.executeAIPageCommand('{ "method": "getZoomLevel" }')
        .then((result) => {
          meow(`getZoomLevel result = ${result}`, 'meowTabInfo][updateWebZoomLevel');
          if (result) {
            const r: getZoomLevelResult = JSON.parse(result);
            if (r && typeof r.zoomLevel === 'number' && !Number.isNaN(r.zoomLevel)) {
              this.zoomLevel = Math.round(r.zoomLevel * 10) * 10;
            }
          }
        })
        .catch((e: BusinessError) => {
          meow(`getZoomLevel failed, error = ${e}`, 'meowTabInfo][updateWebZoomLevel', meowLevel.ERROR);
        });
    } catch (e) {
      meow(`executeAIPageCommand execution failed, error = ${e}`, 'meowTabInfo][updateWebZoomLevel', meowLevel.ERROR);
    }
  }

  // Operations

  refresh() {
    try {
      this.controller?.refresh();
    } catch (e) {
      meow(`this.controller?.refresh(); failed: ${e}`, 'meowTabInfo][refresh', meowLevel.ERROR);
    }
  }

  stop() {
    try {
      this.controller?.stop();
    } catch (e) {
      meow(`this.controller?.stop(); failed: ${e}`, 'meowTabInfo][stop', meowLevel.ERROR);
    }
  }

  /**
   * Go back.
   * @returns True if successful.
   */
  goBack() {
    try {
      if (this.controller?.accessBackward()) {
        this.controller?.backward();
        return true;
      }
    } catch (e) {
      meow(`this.controller?.back(); failed: ${e}`, 'meowTabInfo][goBack', meowLevel.ERROR);
    }
    return false;
  }

  goForward() {
    try {
      if (this.controller?.accessForward()) {
        this.controller?.forward();
        return true;
      }
    } catch (e) {
      meow(`this.controller?.forward(); failed: ${e}`, 'meowTabInfo][goForward', meowLevel.ERROR);
    }
    return false;
  }

  goHome() {
    try {
      if (userHomeUrl()) {
        this.controller?.loadUrl(userHomeUrl());
      } else {
        this.controller?.loadUrl('resource://rawfile/Meow.html');
      }
    } catch (e) {
      meow(`this.controller?.loadUrl(userHomeUrl()); failed: ${e}`, 'meowTabInfo][goHome', meowLevel.ERROR);
    }
  }

  /**
   * Search in page.
   */
  searchInPage() {
    try {
      this.controller?.searchAllAsync(this.inputSearchKey);
      this.isSearching = true;
      this.searchedSearchKey = this.inputSearchKey || '';
      meow(`Submit in-page search for [${this.inputSearchKey}]!`, 'meowTabInfo][searchInPage', meowLevel.INFO);
    } catch (e) {
      meow(`Failed to submit in-page search for [${this.inputSearchKey}]: ${e}`, 'meowTabInfo][searchInPage', meowLevel.ERROR);
    }
  }

  /**
   * Search last.
   */
  searchLast() {
    try {
      this.controller?.searchNext(false);
    } catch (e) {
      meow(`Failed to search last for [${this.searchedSearchKey}]: ${e}`, 'meowTabInfo][currentTabSearchLast', meowLevel.ERROR);
    }
  }

  /**
   * Search next.
   */
  searchNext() {
    try {
      this.controller?.searchNext(true);
    } catch (e) {
      meow(`Failed to search next for [${this.searchedSearchKey}]: ${e}`, 'meowTabInfo][currentTabSearchNext', meowLevel.ERROR);
    }
  }

  /**
   * Cancel current search.
   */
  searchCancel() {
    try {
      this.controller?.clearMatches();
      this.isSearching = false;
      this.inputSearchKey = '';
      this.searchedSearchKey = '';
      this.searchResultCount = 0;
      this.currentSearchResultIdx = 0;
      this.searchIsDone = true;
    } catch (e) {
      meow(`Failed to cancel for [${this.searchedSearchKey}]: ${e}`, 'meowTabInfo][currentTabSearchCancel', meowLevel.ERROR);
    }
  }

  // Web settings

  /**
   * Override tab user agent. If param is omitted, this would use the system default UA.
   * @param newUA The new user agent.
   */
  overrideTabUA(newUA: string = webview.WebviewController.getDefaultUserAgent()) {
    this.lockedOverrideUA = newUA;
    try {
      this.controller?.setCustomUserAgent(newUA);
      this.uaInTheory = newUA;
      this.saveWebState('WoofQuickUA');
      meow(`Override tab user agent to: ${newUA}`, 'meowTabInfo][overrideTabUA');
    } catch (e) {
      meow(`Failed: ${e}`, 'meowTabInfo][overrideTabUA', meowLevel.ERROR);
    }
    applyUserAgentClientHints(this.controller);
  }

  // Requests

  onControllerAttached() {
    // Slim UA
    this.updateSlimOrHostUA();

    // A locked override UA has the highest priority. updateSlimOrHostUA() skips it,
    // so make sure a freshly attached controller (e.g. restored tab) gets both the UA and its metadata.
    if (this.lockedOverrideUA != undefined) {
      try {
        this.controller?.setCustomUserAgent(this.lockedOverrideUA);
        this.uaInTheory = this.lockedOverrideUA;
      } catch (e) {
        meow(`Failed to apply locked override UA on attach: ${e}`, 'meowTabInfo][onControllerAttached', meowLevel.ERROR);
      }
      applyUserAgentClientHints(this.controller);
    }

    // Ad blocker
    if (useAdBlock()) {
      try {
        this.controller!.enableAdsBlock(true);
      } catch (e) {
        meow(`enableAdsBlock failed: ${e}`, 'meowTabInfo][onControllerAttached', meowLevel.ERROR);
      }
    }

    // Set Default error page
    try {
      this.controller!.setErrorPageEnabled(true);
    } catch (e) {
      meow(`setErrorPageEnabled failed: ${e}`, 'meowTabInfo][onControllerAttached', meowLevel.ERROR);
    }

    // Set intelligent tracking prevention
    try {
      let itp = intelligentTrackingPrevention();
      this.controller!.enableIntelligentTrackingPrevention(itp);
      // meow(`ArkWeb Intelligent Tracking Prevention [${itp}]!`, 'meowTabInfo][onControllerAttached');
    } catch (e) {
      meow(`enableIntelligentTrackingPrevention error: ${e}`, 'meowTabInfo][onControllerAttached', meowLevel.ERROR);
    }

    // Set download delegate
    try {
      const delegate = getMyDawn().delegate;
      this.controller?.setDownloadDelegate(delegate);
      meow(`setDownloadDelegate for the new tab!`, 'meowTabInfo][onControllerAttached');
    } catch (e) {
      meow(`setDownloadDelegate error: ${e}`, 'meowTabInfo][onControllerAttached', meowLevel.ERROR);
    }

    // Restore if possible.
    // No effect for new tabs. Trust me :P
    this.restoreWebState().then(() => {
      if (!this.restoringWebState) {
        return; // Nothing to maintain in this case.
      }
      if (this.url == '' && !this.canBack && !this.canForw) {
        // Is Meow blank
        this.restoringWebState = false;
        meow(`Set this.restoringWebState = false; for a blank page!`, 'meowTabInfo][onControllerAttached');
      }
    });
  }

  requestLoad(event: OnLoadInterceptEvent) {
    // Intercept jumps
    let intercept = false;
    const url: string = event.data.getRequestUrl();
    const scheme = url.split(':')[0];
    if (!viewableSchemes.includes(scheme)) {
      intercept = true;
      // Ask for decision from the user to jump or not.
      meow(`Jump to [${url}]?`, 'meowTabInfo][requestload');
      requestDialog(this.myUi.myDialog, openDialogRequestType.JUMP, [this.url, event.data.getRequestUrl()], true);
    }
    return intercept;
  }

  requestActivateContent() {
    this.myUi.myTabs.switchTo(this);
    meow(`Activate! ${this.url}`, 'WebNode][onActivateContent');
  }

  requestExit() {
    const myTabs = this.myUi.myTabs;
    myTabs.closeTab(myTabs.tabs.indexOf(this));
    this.popupController = undefined;
    meow(`Exit! ${this.url}`, 'WebNode][onWindowExit');
  }

  requestNewTab(url: string, controller: WebviewController, delaySwitch: boolean = false) {
    animateToImmediately(defaultAnimation(), () => {
      this.myUi.myTabs.newTabBare(url, controller, delaySwitch);
    });
  }

  requestNewPopup(event: OnWindowNewEvent) {
    // Show dialog.
    if (!this.popupController) {
      this.popupController = new webview.WebviewController();
    }

    animateToImmediately(defaultAnimation(), () => {
      this.showingPopup = true;
      event.handler.setWebController(this.popupController);
    });
  }

  requestFullScreen(event: FullScreenEnterEvent) {
    this.myUi.webFullscreenHandler?.exitFullScreen(); // Exit current handler.
    this.myUi.webFullscreenHandler = event.handler;
    if (this.myUi.fullscreenStatus == meowUiFullscreenStatus.NONE) {
      this.myUi.fullscreenFull();
    }
  }

  requestFullScreenExit() {
    this.myUi.webFullscreenHandler?.exitFullScreen();
    this.myUi.webFullscreenHandler = undefined;
    this.myUi.fullscreenExit();
  }

  requestAlert(event: OnAlertEvent) {
    this.myUi.myWebDialog.requestOpen(openDialogRequestType.ALERT, event, this, originOf(event.url), domainOf(event.url));
    return true;
  }

  requestConfirm(event: OnConfirmEvent) {
    this.myUi.myWebDialog.requestOpen(openDialogRequestType.CONFIRM, event, this, originOf(event.url), domainOf(event.url));
    return true;
  }

  requestPrompt(event: OnPromptEvent) {
    this.myUi.myWebDialog.requestOpen(openDialogRequestType.PROMPT, event, this, originOf(event.url), domainOf(event.url));
    return true;
  }

  requestSslError(event: SslErrorEvent) {
    if (!event) {
      return;
    }
    try {
      const origin = originOf(event.url);
      const domain = domainOf(event.url);
      const extraPolicies = getWebExtraPoliciesFor(origin, domain, this.domain || '', this.sslPolicy, this.geolocationPolicy, this.screenCapturePolicy);
      if (extraPolicies.sslPolicy == WebPermissionOption.AUTO_PERMIT) {
        event.handler.handleConfirm();
      } else if (extraPolicies.sslPolicy == WebPermissionOption.AUTO_DENY) {
        event.handler.handleCancel();
      } else {
        // Ask each time
        this.myUi.myWebDialog.requestOpen(openDialogRequestType.SSL_ERROR, event, this, origin, domain);
      }
    } catch (e) {
      meow(`Failed to handle SSL error: ${e}`, 'meowTabInfo][requestSslError', meowLevel.ERROR);
      try {
        event.handler.handleCancel();
      } catch (e2) {
        meow(`Failed to cancel SSL error after handler error: ${e2}`, 'meowTabInfo][requestSslError', meowLevel.ERROR);
      }
    }
  }

  async requestProtectedResources(event: OnPermissionRequestEvent, context: common.UIAbilityContext) {
    try {
      const origin = event.request.getOrigin();
      const domain = domainOf(origin);
      const allowed: string[] = [];
      const denied: string[] = [];
      const remaining: string[] = [];
      classifyProtectedResources(event, allowed, denied, remaining, origin, domain, this.domain || '', this.allowedProtectedResources, this.autoDenyProtectedResources);
      if (remaining.length == 0) {
        await requestUserPermissionFromProtectedResourceTypes(context, allowed);
        event.request.grant(allowed);
        meow(`Directly granted: [${allowed.join(', ')}]`, 'meowTabInfo][requestProtectedResources', meowLevel.WARN);
        return;
      }
      // Need further ask (new, not formerly allowed protected resources), request a dialog.
      const req = this.myUi.myWebDialog.requestOpen(openDialogRequestType.PROTECTED_RESOURCES, [event, this], this, origin, domain);
      req.allowedProtectedResources = allowed;
      req.deniedProtectedResources = denied;
      req.remainingProtectedResources = remaining;
    } catch (e) {
      meow(`Failed to handle protected resource request: ${e}`, 'meowTabInfo][requestProtectedResources', meowLevel.ERROR);
      try {
        event.request.grant([]);
      } catch (e2) {
        meow(`Failed to deny protected resources after handler error: ${e2}`, 'meowTabInfo][requestProtectedResources', meowLevel.ERROR);
      }
    }
  }

  /**
   * Completes a PROTECTED_RESOURCES request after the final allowed list is known.
   * Called from WoofProtectedResourcesCard buttons and meowWebDialogManager.dismissFromUser.
   * The allowed list is final; resources that were still undecided have already
   * been added to denied.
   *
   * @param isCancelled Returns true when the tab is sleeping, the tab is closing,
   * or the window is closing before the ArkWeb callback is called.
   * @param domain Domain of the request. Allowed resources are remembered in
   * the tab's in-memory lists only when this is non-empty and matches the
   * current page domain.
   */
  async completeProtectedResourceRequest(
    event: OnPermissionRequestEvent,
    allowed: string[],
    denied: string[],
    context: common.UIAbilityContext | undefined,
    isCancelled?: () => boolean,
    domain?: string,
  ) {
    // Remember allowed resources for the current page. Requests from a page
    // that is no longer current must not modify the current page's lists.
    if (domain === undefined || (domain != '' && (this.domain || '') == domain)) {
      for (const per of allowed) {
        rememberProtectedResource(this.allowedProtectedResources, this.autoDenyProtectedResources, per, true);
      }
    }

    if (isCancelled?.()) {
      meow('Protected resource request cancelled because the tab is sleeping or closing, or the window is closing.', 'meowTabInfo][completeProtectedResourceRequest', meowLevel.WARN);
      return;
    }
    if (!context) {
      meow('UIAbilityContext is unavailable; denying the protected resource request.', 'meowTabInfo][completeProtectedResourceRequest', meowLevel.ERROR);
      denyProtectedResourceRequest(event, allowed, denied);
      return;
    }

    try {
      // Request the matching system permissions.
      await requestUserPermissionFromProtectedResourceTypes(context, allowed);
      if (isCancelled?.()) {
        // The Web node has been destroyed; do not call the old ArkWeb handler.
        meow('Protected resource request cancelled while waiting for the system permission prompt.', 'meowTabInfo][completeProtectedResourceRequest', meowLevel.WARN);
        return;
      }
      // Call the ArkWeb permission callback.
      event.request.grant(allowed);
      meow(`Granted: [${allowed}], denied: [${denied}]`, 'meowTabInfo][completeProtectedResourceRequest', meowLevel.WARN);
    } catch (e) {
      meow(`Failed to submit protected resources: ${e}`, 'meowTabInfo][completeProtectedResourceRequest', meowLevel.ERROR);
      if (!isCancelled?.()) {
        denyProtectedResourceRequest(event, allowed, denied);
      }
    }
  }

  requestScreenCapture(event: OnScreenCaptureRequestEvent) {
    try {
      const origin = event.handler.getOrigin();
      const domain = domainOf(origin);
      const extraPolicies = getWebExtraPoliciesFor(origin, domain, this.domain || '', this.sslPolicy, this.geolocationPolicy, this.screenCapturePolicy);
      if (extraPolicies.screenCapturePolicy == WebPermissionOption.AUTO_PERMIT) {
        event.handler.grant({ captureMode: WebCaptureMode.HOME_SCREEN });
      } else if (extraPolicies.screenCapturePolicy == WebPermissionOption.AUTO_DENY) {
        event.handler.deny();
      } else {
        // Ask each time
        this.myUi.myWebDialog.requestOpen(openDialogRequestType.SCREEN_CAPTURE, [event, this], this, origin, domain);
      }
    } catch (e) {
      meow(`Failed to handle screen-capture request: ${e}`, 'meowTabInfo][requestScreenCapture', meowLevel.ERROR);
      try {
        event.handler.deny();
      } catch (e2) {
        meow(`Failed to deny screen capture after handler error: ${e2}`, 'meowTabInfo][requestScreenCapture', meowLevel.ERROR);
      }
    }
  }

  async requestGeolocation(event: OnGeolocationShowEvent, context: common.UIAbilityContext) {
    try {
      const origin = event.origin;
      const domain = domainOf(origin);
      const extraPolicies = getWebExtraPoliciesFor(origin, domain, this.domain || '', this.sslPolicy, this.geolocationPolicy, this.screenCapturePolicy);
      if (extraPolicies.geolocationPolicy == WebPermissionOption.AUTO_PERMIT) {
        await requestUserPermission(context, ['ohos.permission.LOCATION', 'ohos.permission.APPROXIMATELY_LOCATION']);
        event.geolocation.invoke(event.origin, true, false);
      } else if (extraPolicies.geolocationPolicy == WebPermissionOption.AUTO_DENY) {
        event.geolocation.invoke(event.origin, false, false);
      } else {
        // Ask each time
        this.myUi.myWebDialog.requestOpen(openDialogRequestType.WEB_GEOLOCATION, [event, this], this, origin, domain);
      }
    } catch (e) {
      meow(`Failed to handle geolocation request: ${e}`, 'meowTabInfo][requestGeolocation', meowLevel.ERROR);
      try {
        event.geolocation.invoke(event.origin, false, false);
      } catch (e2) {
        meow(`Failed to deny geolocation after handler error: ${e2}`, 'meowTabInfo][requestGeolocation', meowLevel.ERROR);
      }
    }
  }

  /**
   * Request client (SSL) authentication.
   * Adapted from https://developer.huawei.com/consumer/cn/doc/harmonyos-references/arkts-basic-components-web-events#onverifypin22
   *
   * @param event The OnClientAuthenticationEvent.
   */
  requestClientAuthentication(event: OnClientAuthenticationEvent) {
    // 收到客户端证书请求事件
    meow(`onClientAuthenticationRequest!`, 'requestClientAuthentication');
    let certTypes: Array<certificateManagerDialog.CertificateType> = [
      certificateManagerDialog.CertificateType.CREDENTIAL_UKEY,
      certificateManagerDialog.CertificateType.CREDENTIAL_USER,
      certificateManagerDialog.CertificateType.CREDENTIAL_APP,
    ];
    let certPurpose: certificateManager.CertificatePurpose = certificateManager.CertificatePurpose.PURPOSE_ALL;
    // 调用证书管理，打开证书选择框
    certificateManagerDialog.openAuthorizeDialog(UIContext.getCallingScopeUIContext()?.getHostContext(), { certTypes: certTypes, certPurpose: certPurpose })
      .then((data: certificateManagerDialog.CertReference) => {
        meow(`openAuthorizeDialog request cred auth success`, 'requestClientAuthentication');
        // This is bad. HarmonyOS has multiple sets of enums to represent credential / certificate types...
        const typeMap = new Map<certificateManagerDialog.CertificateType, CredentialType>([
          [certificateManagerDialog.CertificateType.CREDENTIAL_UKEY, CredentialType.CREDENTIAL_UKEY],
          [certificateManagerDialog.CertificateType.CREDENTIAL_USER, CredentialType.CREDENTIAL_USER],
          [certificateManagerDialog.CertificateType.CREDENTIAL_APP, CredentialType.CREDENTIAL_APP],
        ]);
        const type = typeMap.get(data.certType) ?? CredentialType.CREDENTIAL_UKEY;
        try {
          event.handler.confirm(data.keyUri, type);
        } catch (e) {
          meow(`event.handler.confirm(data.keyUri, ${type}); failed, err: ${JSON.stringify(e)}`, 'requestClientAuthentication', meowLevel.ERROR);
        }
      }).catch((err: BusinessError) => {
        // Note that if no certificate is available on the device, this would throw ↓ and this is normal. Just install a certificate and the dialog would show.
        // 29700001: Internal error. Possible causes: 1. IPC communication failed; 2. Memory operation error; 3. File operation error.
        meow(`openAuthorizeDialog request cred auth failed, err: ${JSON.stringify(err)}`, 'requestClientAuthentication', meowLevel.ERROR);
        try {
          event.handler.cancel();
        } catch (_) {
          /* best effort */
        }
      });
  }

  /**
   * Request PIN verification.
   * Adapted from https://developer.huawei.com/consumer/cn/doc/harmonyos-references/arkts-basic-components-web-events#onverifypin22
   *
   * @param event The VerifyPinEvent.
   */
  requestVerifyPin(event: VerifyPinEvent) {
    // 收到PIN码认证请求事件
    meow(`onVerifyPin`, 'requestVerifyPin');
    // 调用证书管理，打开PIN码输入框
    certificateManagerDialog.openUkeyAuthDialog(UIContext.getCallingScopeUIContext()?.getHostContext(), { keyUri: event.identity })
      .then(() => {
        // 通知webPIN码认证成功
        meow(`onVerifyPin success`, 'requestVerifyPin');
        event.handler.confirm(PinVerifyResult.PIN_VERIFICATION_SUCCESS);
      }).catch((err: BusinessError) => {
        // 通知webPIN码认证失败
        meow(`onVerifyPin fail ${err}`, 'requestVerifyPin', meowLevel.ERROR);
        event.handler.confirm(PinVerifyResult.PIN_VERIFICATION_FAILED);
      });
  }

  requestHttpAuth(event: OnHttpAuthRequestEvent) {
    if (event.handler.isHttpAuthInfoSaved()) {
      meow(`HttpAuthInfo saved, skip`, 'requestHttpAuth', meowLevel.WARN);
      return;
    }

    this.myUi.myWebDialog.requestOpen(openDialogRequestType.HTTP_AUTH, event, this, originOf(this.url), domainOf(this.url));
  }

  receiveSearchResult(result: OnSearchResultReceiveEvent) {
    if (!this.isSearching) {
      return;
    }
    this.currentSearchResultIdx = result.activeMatchOrdinal;
    this.searchResultCount = result.numberOfMatches;
    this.searchIsDone = result.isDoneCounting;
  }
}
