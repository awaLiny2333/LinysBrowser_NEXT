import lazy { unifiedDataChannel } from "@kit.ArkData";
import lazy { fastbuffer } from "@kit.ArkTS";
import lazy { webview } from "@kit.ArkWeb";
import lazy { meow, meowLevel } from "../../../../catstypicalframework/utils/catsLogger";
import lazy { listFilesUnderDir, readArrayBuffer, saveHybridSafe } from "../../../../catstypicalframework/utils/storage";
import lazy { domainOf } from "../../../../catstypicalframework/utils/url";
import lazy { archiveWeb, printWeb } from "../../../../catstypicalframework/utils/web";
import { maximumWebScaleLevel, minimumWebScaleLevel } from "../../../../components/constants";
import lazy { defaultAnimation } from "../../../../components/settings";
import { endDragUiInAllWindows, meowUiHost } from "../../../system/windows/classes/meowUiHost";
import lazy { getCreateMyApp } from "../../../system/windows/scripts/helpers";
import { applyAdBlockerExceptions } from "../scripts/adBlocker";
import { applyThirdPartyCookies } from "../scripts/cookies";
import lazy { applyUserAgentFromSettings } from "../scripts/userAgents";
import { meowTabInfo } from "./meowTabInfo";
import lazy { TabNodeController } from "./WebNode";

/**
 * The Unified Type name of meowTabInfo items.
 * This is used to verify the dropped items to the window.
 */
export const meowTabInfoUnifiedType = 'ApplicationDefined.meowTabInfo.flag';

@ObservedV2
export class meowTabsBunch {
  uiContext: UIContext;
  myUi: meowUiHost;
  static initialized: boolean = false;
  @Trace tabs: meowTabInfo[] = [];
  @Trace currentTab: meowTabInfo | undefined = undefined;
  // Promise lock
  private static initPromise: Promise<void> | undefined = undefined;

  constructor(uiContext: UIContext, myUi: meowUiHost) {
    this.uiContext = uiContext;
    this.myUi = myUi;
  }

  static async init() {
    if (meowTabsBunch.initialized) return;
    if (meowTabsBunch.initPromise) return meowTabsBunch.initPromise;

    meowTabsBunch.initPromise = (async () => {
      const startTime = Date.now();
      // User agent
      applyUserAgentFromSettings();
      // Cookies
      applyThirdPartyCookies();
      // Ad blocks
      applyAdBlockerExceptions();
      // await applyEasyListFromDisk();
      "设置的自定义规则文件在应用进程内对所有的Web组件生效，是一个应用级全局配置文件，并将持久化，应用重启后可继续工作。";
      // Finish
      meowTabsBunch.initialized = true;
      meow(`Initialized in ${Date.now() - startTime} ms`, 'meowTabsBunch][init', meowLevel.WARN);
    })();
    return meowTabsBunch.initPromise;
  }

  /**
   * Called to destroy this tabsBunch. Usually used when the window is closed.
   * Calls the tabs in this bunch to destroy themselves.
   */
  requestDestroy() {
    for (const element of this.tabs) {
      element.requestDestroyNode();
    }
    try {
      webview.WebviewController.trimMemoryByPressureLevel(webview.PressureLevel.MEMORY_PRESSURE_LEVEL_CRITICAL);
    } catch (e) {
      meow(`webview.WebviewController.trimMemoryByPressureLevel(webview.PressureLevel.MEMORY_PRESSURE_LEVEL_CRITICAL); failed: ${e}`, 'meowTabsBunch][requestDestroy', meowLevel.ERROR);
    }
  }

  // WEBSTATES

  get workingDir() {
    return this.myUi.workingDir;
  }

  /**
   * Restores tab shells from the given WebState directory. An empty directory
   * leaves the window empty (no fallback tab is created).
   *
   * @param dir The directory to load WebState files from.
   * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026 (use passed directory and clamp stat index)
   */
  async loadAllStatesFromDir(dir: string) {
    const startTime = Date.now();
    if (!meowTabsBunch.initialized) {
      await meowTabsBunch.init();
    }
    meow(`About to load all webstates from [${dir}] to [${this.myUi.windowId}]! (${Date.now() - startTime} ms)`, 'meowTabsBunch][loadAllStatesFromDir', meowLevel.WARN);

    // Read tabs
    const tabs2bAdded: meowTabInfo[] = [];
    const files = await listFilesUnderDir(dir) || [];
    // Only canonical tab state IDs are tabs. This excludes _label/_url/_ua files,
    // stat, and saveHybridSafe temp leftovers such as <id>.tmp.<timestamp>.<uuid>.
    const baseFiles = files.filter(name => /^meow_[0-9a-f]+$/.test(name));
    baseFiles.sort((a, b) => a.localeCompare(b));

    // Use parallel promises to accelerate.
    const readPromises = baseFiles.map(async (stateName) => {
      const newTab = new meowTabInfo(this.myUi);
      newTab.restoringWebState = true; // Mark the tab to be restored / restorable?
      newTab.webStateId = stateName;
      const labelPath = `${dir}/${stateName}_label`;

      try {
        const label = fastbuffer.from(await readArrayBuffer(labelPath)).toString();
        newTab.title = label;
        meow(`Read label: [${label}] from [${labelPath}]`, 'meowTabsBunch][loadAllStatesFromDir');
      } catch (e) {
        meow(`Read label failed: ${e}`, 'meowTabsBunch][loadAllStatesFromDir', meowLevel.ERROR);
      }
      return newTab;
    });
    tabs2bAdded.push(...await Promise.all(readPromises));

    // Read stat
    const statPath = `${dir}/stat`;
    let switchTargetIdx = 0;
    try {
      const stat = fastbuffer.from(await readArrayBuffer(statPath)).toString();
      if (stat) {
        const statParts = stat.split(' ');
        if (statParts.length > 0) {
          switchTargetIdx = Number.parseInt(statParts[0]);
          if (isNaN(switchTargetIdx)) switchTargetIdx = 0; // If the file is broken?
          meow(`Switching to tab ${switchTargetIdx} based on stat file`, 'meowTabsBunch][loadAllStatesFromDir', meowLevel.WARN);
        }
      }
    } catch (e) {
      meow(`Read stat failed: ${e}`, 'meowTabsBunch][loadAllStatesFromDir', meowLevel.ERROR);
    }

    if (baseFiles.length <= 0) {
      // Nothing works
      return;
    }

    // Clamp a corrupted/out-of-range stat index; switchTo clamps the upper
    // bound but a negative index would clear currentTab.
    switchTargetIdx = Math.max(0, Math.min(switchTargetIdx, baseFiles.length - 1));

    // Push and switch
    // We need a setTimeout to make animation work.
    await new Promise<void>((resolve) => {
      setTimeout(() => {
        animateToImmediately(defaultAnimation(), () => {
          this.tabs.push(...tabs2bAdded);
          this.switchTo(switchTargetIdx);
        });
        meow(`Loaded all webstates in ${Date.now() - startTime} ms`, 'meowTabsBunch][loadAllStatesFromDir', meowLevel.WARN);
        resolve();
      });
    });
  }

  /**
   * Saves the stat of this bunch to the disk.
   * Works together with the web state system.
   */
  async updateSaveStat() {
    let stat = '0';
    if (!this.currentTab) {
      meow(`No current tab`, 'meowTabsBunch][updateStat', meowLevel.WARN);
    } else {
      stat = `${this.tabs.indexOf(this.currentTab)}`;
    }
    const statPath = `${this.workingDir}/stat`;
    await saveHybridSafe(statPath, stat, true);
  }

  /**
   * Requests a tab to sleep.
   * @param index The index of the tab to sleep.
   * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026 (keep the delayed switch identity-safe)
   */
  async requestSleep(index: number) {
    if (index < 0 || index >= this.tabs.length) {
      meow(`Index ${index} out of bounds!`, 'meowTabsBunch][requestSleep', meowLevel.ERROR);
      return;
    }
    const sleepingTab = this.tabs[index];
    await sleepingTab.requestSleep();
    // Set UI correctly if closing the current-viewing tab. Only clear currentTab
    // if this exact tab is still current and still asleep; the user may have
    // opened/switched tabs while the async sleep was finishing, or re-selected
    // (woken) this tab before the delayed switch.
    if (this.currentTab == sleepingTab && !sleepingTab.controller) {
      setTimeout(() => {
        if (this.currentTab == sleepingTab && !sleepingTab.controller) {
          animateToImmediately(defaultAnimation(), () => {
            this.switchTo(undefined);
          });
        }
      }); // Use timeout to protect animation.
    }
  }

  // DRAG & DROP

  /**
   * Drops a tab into the dedicated MyApp tunnel
   * And packs a unifiedData.
   *
   * @param tab The meowTabInfo.
   * @returns unifiedData with applicationDefinedType of meowTabInfoUnifiedType.
   */
  dropTabIntoMyAppTunnel(tab: meowTabInfo) {
    getCreateMyApp().dataTunnelForTabs = tab;

    // Fill data :P
    let unifiedData = new unifiedDataChannel.UnifiedData();

    // Application defined item record
    let r = new unifiedDataChannel.ApplicationDefinedRecord();
    r.applicationDefinedType = meowTabInfoUnifiedType;
    unifiedData.addRecord(r);

    return unifiedData;
  }

  /**
   * Adopts a tab dropped on a tab bar. Reads the payload when possible to avoid
   * acting on a stale tab tunnel; if the payload cannot be read synchronously,
   * falls back to the tunnel (the tab bar's original behavior).
   * @param event The drop event received by the tab bar.
   * @returns True if a tab was adopted.
   */
  receiveTabFromDragEvent(event: DragEvent): boolean {
    const tunnel = getCreateMyApp().dataTunnelForTabs;
    if (!tunnel) {
      meow(`No tab info`, 'meowTabsBunch][receiveTabFromDragEvent', meowLevel.WARN);
      return false;
    }

    let records: unifiedDataChannel.UnifiedRecord[] = [];
    try {
      records = event.getData().getRecords();
    } catch (e) {
      meow(`Failed to read drag data, using tab tunnel: ${e}`, 'meowTabsBunch][receiveTabFromDragEvent', meowLevel.WARN);
    }
    if (records.length > 0) {
      let hasTabRecord = false;
      for (const record of records) {
        try {
          if (record.getTypes().join('.') === meowTabInfoUnifiedType) {
            hasTabRecord = true;
            break;
          }
        } catch (e) {
          meow(`Failed to inspect drag record types: ${e}`, 'meowTabsBunch][receiveTabFromDragEvent', meowLevel.WARN);
        }
      }
      if (!hasTabRecord) {
        meow(`Drop on tab bar has no tab record; ignoring stale tab tunnel.`, 'meowTabsBunch][receiveTabFromDragEvent', meowLevel.WARN);
        getCreateMyApp().dataTunnelForTabs = undefined;
        return false;
      }
    }

    return this.receiveTabFromMyAppTunnel();
  }

  /**
   * Receives a tabInfo from the dedicated MyApp tunnel
   * and moves it from its original window to here.
   * @returns True if the tab was adopted; false if there is no valid source tab.
   */
  receiveTabFromMyAppTunnel(): boolean {
    const tabInfo = getCreateMyApp().dataTunnelForTabs;
    if (!tabInfo) {
      meow(`No tab info`, 'meowTabsBunch][receiveTabFromMyAppTunnel', meowLevel.WARN);
      return false;
    }
    // The tunnel is single-slot; clearing it here makes sure a finished or
    // rejected drop cannot leave a stale tab behind for a later drag.
    getCreateMyApp().dataTunnelForTabs = undefined;

    let sourceTabs: meowTabsBunch;
    let sourceIndex = -1;
    try {
      sourceTabs = tabInfo.myUi.myTabs;
      sourceIndex = sourceTabs.tabs.indexOf(tabInfo);
    } catch (e) {
      meow(`Failed to locate dragged tab in its source window: ${e}`, 'meowTabsBunch][receiveTabFromMyAppTunnel', meowLevel.ERROR);
      return false;
    }
    if (sourceIndex < 0) {
      meow(`Dragged tab [${tabInfo.title}] is no longer in its source window. Rejected.`, 'meowTabsBunch][receiveTabFromMyAppTunnel', meowLevel.WARN);
      return false;
    }

    meow(`Received tab info from MyApp tunnel`, 'meowTabsBunch][receiveTabFromMyAppTunnel', meowLevel.WARN);

    // Process
    const sourceWebDialogs = tabInfo.myUi.myWebDialog;
    const destinationWebDialogs = this.myUi.myWebDialog;

    // Off-duty handover
    tabInfo.aboutToBeReceived();
    sourceWebDialogs.transferForTab(tabInfo, destinationWebDialogs);
    tabInfo.myUi = this.myUi;
    tabInfo.refreshWebStateId();

    sourceTabs.tabs.splice(sourceIndex, 1);
    this.tabs.push(tabInfo);

    this.switchTo(tabInfo);
    tabInfo.saveWebState('move');
    tabInfo.wsBackupReqTmId = undefined;
    return true;
  }

  /**
   * Called when the tab is dropped to elsewhere.
   * In the .onDropEnd() events from Tabs panels from where tabs are dragged away.
   */
  sendFinish() {
    // Clear tunnel.
    getCreateMyApp().dataTunnelForTabs = undefined;
    meow(`getCreateMyApp().dataTunnelForTabs = undefined`, 'meowTabsBunch][sendFinish', meowLevel.WARN);
    // Clear drag UI state of all app windows.
    endDragUiInAllWindows('tab-drag-end');
    // If I sent the tab currently viewing, then switch to another tab.
    if (this.currentTab == undefined) {
      if (this.tabs.length == 0) {
        this.switchTo(undefined);
      } else {
        this.switchTo(0);
      }
    }
    this.updateSaveStat();
  }

  // ACTIONS

  /**
   * Loads a URL on the current tab. If there is no loadable current tab
   * (no tabs at all, every tab is asleep, or the current tab is in the middle
   * of sleeping), creates a new tab with the URL.
   *
   * @param url The URL to load.
   * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026 (handle missing/sleeping current tab)
   */
  async loadOnCurrentTab(url: string) {
    if (!this.currentTab?.controller || this.currentTab.sleepPending) {
      await this.newTabWrapped(url);
      return;
    }
    try {
      this.currentTab.restoringWebState = false;
      this.currentTab.controller.loadUrl(url);
    } catch (e) {
      meow(`failed: ${e}`, 'meowTabsBunch][loadOnCurrentTab', meowLevel.ERROR);
    }
  }

  /**
   * Create a new tab, do the initialization if found not init.
   * @param overwriteUrl A specific url to use?
   * @returns The new meowTabInfo.
   */
  async newTabWrapped(overwriteUrl?: string): Promise<meowTabInfo> {
    if (!meowTabsBunch.initialized) {
      await meowTabsBunch.init();
    }
    return this.newTabBare(overwriteUrl);
  }

  /**
   * Create a new tab, doesn't check initialization.
   * @param overwriteUrl A specific url to use?
   * @param controller A pre-created controller to use?
   * @returns The new meowTabInfo.
   */
  newTabBare(overwriteUrl?: string, controller?: WebviewController, delaySwitch: boolean = false) {
    const newTab = new meowTabInfo(this.myUi);
    newTab.controller = controller || new webview.WebviewController();
    if (overwriteUrl) {
      newTab.url = overwriteUrl;
      newTab.domain = domainOf(overwriteUrl);
      // This tab starts loading with a pre-set url / domain, so onProgressChange will not reload
      // Web Permissions settings for it (urlOld == urlNew / domainOld == domainNew). Load them here
      // before the page starts loading, to behave like the loadUrl-on-existing-tab path.
      newTab.reloadWebPermissionSettings(newTab.domain, newTab.url);
    }
    const newNode = new TabNodeController(this.uiContext, newTab);
    newTab.node = newNode;
    this.tabs.push(newTab);
    if (newTab.url == '') {
      // meow(`New tab created with empty url. Calling requestWebStateUpdate!`, 'meowTabsBunch][newTabBare', meowLevel.WARN);
      newTab.saveWebState('newEmptyTab');
    }

    // Show
    if (delaySwitch) {
      setTimeout(() => {
        this.switchTo(this.tabs.length - 1);
      }, 200); // TODO: We have to wait a while before the original web finishes processing something... THIS IS NOT ELEGANT
    } else {
      this.switchTo(this.tabs.length - 1);
    }

    // Return the meowTabInfo.
    return newTab;
  }

  /**
   * Close a tab.
   * @param idx The tab index.
   */
  closeTab(idx: number) {
    if (idx < 0 || idx >= this.tabs.length) {
      meow(`Index ${idx} out of bounds!`, 'meowTabsBunch][closeTab', meowLevel.ERROR);
      return;
    }

    const closedTab = this.tabs[idx];
    if (!closedTab?.node) {
      meow(`closedTab?.node is undefined`, 'meowTabsBunch][closeTab', meowLevel.WARN);
    }

    this.tabs.splice(idx, 1);

    // Delete web state
    closedTab.onClose();

    if (closedTab == this.currentTab) {
      if (this.tabs.length == 0) {
        this.switchTo(undefined);
      } else {
        this.switchTo(this.tabs.length - 1);
      }
    } else {
      this.updateSaveStat();
    }

    // Request trim memory.
    try {
      webview.WebviewController.trimMemoryByPressureLevel(webview.PressureLevel.MEMORY_PRESSURE_LEVEL_CRITICAL);
    } catch (e) {
      meow(`webview.WebviewController.trimMemoryByPressureLevel(webview.PressureLevel.MEMORY_PRESSURE_LEVEL_CRITICAL); failed: ${e}`, 'meowTabsBunch][requestDestroy', meowLevel.ERROR);
    }
  }

  closeCurrent() {
    if (this.currentTab) {
      this.closeTab(this.tabs.indexOf(this.currentTab));
    }
  }

  /**
   * Switch to a tab. Auto calls the tab to restore web state if it is not active.
   * @param target The tab index or the meowTabInfo itself.
   */
  switchTo(target: number | meowTabInfo | undefined) {
    if (this.currentNode) {
      this.currentNode.detachWeb();
      this.currentNode.rebuild();
    }

    // Switch to nothing...
    if (target === undefined || this.tabs.length == 0) {
      this.currentTab = undefined;
      if (!this.myUi.addressBarFocused) {
        this.myUi.setAddressBarContent('', true, true);
      }
      return;
    }

    if (typeof target == 'number') {
      this.currentTab = this.tabs[Math.min(target, this.tabs.length - 1)];
    } else {
      this.currentTab = target;
    }

    if (!this.currentTab.controller) {
      this.currentTab.controller = new webview.WebviewController();
    }
    // Auto create web node
    if (!this.currentTab.node) {
      const newNode = new TabNodeController(this.myUi.myTabs.uiContext, this.currentTab);
      this.currentTab.node = newNode;
    }

    // Update UA
    this.currentTab.updateSlimOrHostUA();

    // Update Zoom Level
    this.currentTab.updateWebZoomLevel(); // Just for robustness

    // Check and attach
    if (this.currentNode) {
      this.currentNode.attachWeb();
      this.currentNode.rebuild();
      // Show search in page bar
      if (this.currentTab.isSearching && !this.myUi.inPageSearchShow) {
        animateToImmediately(defaultAnimation(), () => {
          this.myUi.inPageSearchShow = true;
        });
      }
      // Update addressbar overlay
      this.myUi.requestShowAddressBarOverlay();
      this.updateSaveStat();
      this.currentTab.syncUrlUI();
      return;
    }

    // Save stat
    this.updateSaveStat();
  }

  /**
   * Refresh the current tab.
   */
  refreshCurrent() {
    if (this.currentTab && !this.currentTab.isLoading) {
      this.currentTab.refresh();
    }
  }

  /**
   * Stop the current tab.
   */
  stopCurrent() {
    if (this.currentTab && this.currentTab.isLoading) {
      this.currentTab.stop();
    }
  }

  /**
   * Refresh or stop the current tab.
   */
  refreshStopCurrent() {
    if (this.currentTab == undefined) {
      meow(`refreshStopCurrent: currentTab is undefined`, 'meowTabsBunch][refreshStopCurrent', meowLevel.ERROR);
      return;
    }
    if (this.currentTab.isLoading) {
      this.currentTab.stop();
    } else {
      this.currentTab.refresh();
    }
  }

  goBackCurrent(): boolean {
    if (this.currentTab) {
      return this.currentTab.goBack();
    }
    return false;
  }

  goForwardCurrent(): boolean {
    if (this.currentTab) {
      return this.currentTab.goForward();
    }
    return false;
  }

  goHomeCurrent() {
    if (this.currentTab) {
      this.currentTab.goHome();
    }
  }

  printCurrent() {
    printWeb(this.currentTab?.controller);
  }

  saveCurrent() {
    archiveWeb(this.currentTab?.controller);
  }

  currentTabControllerPresent() {
    return this.currentTab && this.currentTab.controller;
  }

  async zoomInCurrent() {
    if (!this.currentTabControllerPresent()) {
      return;
    }
    if (this.currentTab) {
      await this.currentTab.updateWebZoomLevel();
      this.currentTab.zoomLevel = Math.min(maximumWebScaleLevel, this.currentTab.zoomLevel + 10);
      await this.zoomCurrent();
    }
  }

  async zoomOutCurrent() {
    if (!this.currentTabControllerPresent()) {
      return;
    }
    if (this.currentTab) {
      await this.currentTab.updateWebZoomLevel();
      this.currentTab.zoomLevel = Math.max(minimumWebScaleLevel, this.currentTab.zoomLevel - 10);
      await this.zoomCurrent();
    }
  }

  /**
   * Use AIPageCommand to zoom current tab to this.currentTab.webScale / 100.
   */
  async zoomCurrent() {
    if (!this.currentTabControllerPresent()) {
      return;
    }
    try {
      const command = `{ "method": "setZoomLevel", "params": { "zoomLevel": ${this.currentTab!.zoomLevel / 100} } }`;
      let result: string = await this.currentTab!.controller!.executeAIPageCommand(command);
      meow(`zoomCurrent(${this.currentTab!.zoomLevel / 100}) executeAIPageCommand result: ${result}`, 'meowTabBunch');
    } catch (error) {
      meow(`zoomCurrent(${this.currentTab!.zoomLevel / 100}) executeAIPageCommand ErrorCode: ${(error as BusinessError).code}, Message: ${(error as BusinessError).message}`, 'meowTabBunch', meowLevel.ERROR);
    }
  }

  // GETTERS

  /**
   * Gets if any of the tabs are doing a webstate saving or history punching.
   */
  get isBusy() {
    let busy = false;
    for (const tab of this.tabs) {
      if (tab.wsBackupReqTmId != undefined || tab.saveHistoryTimeoutId != undefined) {
        busy = true;
        break;
      }
    }
    return busy;
  }

  get currentNode() {
    if (this.currentTab) {
      return this.currentTab.node;
    } else {
      return undefined;
    }
  }

  get currentTabCanBack() {
    return this.currentTab?.canBack;
  }

  get currentTabCanForw() {
    return this.currentTab?.canForw;
  }

  /**
   * Gets the current tab search total result count.
   */
  get currentTabSearchResultCount() {
    return this.currentTab?.searchResultCount;
  }

  /**
   * Gets the current search result index.
   */
  get currentTabSearchIdx() {
    return this.currentTab?.currentSearchResultIdx;
  }

  /**
   * Gets the current tab search is done.
   */
  get currentTabSearchIsDone() {
    return this.currentTab?.searchIsDone;
  }

  /**
   * Gets the current tab search is in search mode.
   */
  get currentTabSearchIsSearching() {
    return this.currentTab?.isSearching;
  }

  /**
   * Gets the current tab search key in the input field.
   */
  get currentTabSearchInputKey() {
    return this.currentTab?.inputSearchKey;
  }

  /**
   * Gets the current tab search key that is searched last time.
   */
  get currentTabSearchSearchedKey() {
    return this.currentTab?.searchedSearchKey;
  }

  // IN-PAGE SEARCH

  /**
   * Sets the current tab search key.
   */
  currentTabSearchSetKey(searchKey: string) {
    if (this.currentTab) {
      this.currentTab.inputSearchKey = searchKey;
    } else {
      meow(`No current tab found!`, 'meowTabBunch][setCurrentTabSearchKey', meowLevel.WARN);
    }
  }

  /**
   * Submits the search on current tab.
   */
  currentTabSearchSubmit() {
    if (!this.currentTab) {
      meow(`No current tab found!`, 'meowTabBunch][submitCurrentTabSearchKey', meowLevel.WARN);
      return;
    }
    this.currentTab.searchInPage();
  }

  /**
   * Go to last search result on current tab.
   */
  currentTabSearchLast() {
    if (!this.currentTab) {
      meow(`No current tab found!`, 'meowTabBunch][currentTabSearchLast', meowLevel.WARN);
      return;
    }
    this.currentTab.searchLast();
  }

  /**
   * Go to next search result on current tab.
   */
  currentTabSearchNext() {
    if (!this.currentTab) {
      meow(`No current tab found!`, 'meowTabBunch][currentTabSearchNext', meowLevel.WARN);
      return;
    }
    this.currentTab.searchNext();
  }

  /**
   * Cancel search on current tab.
   */
  currentTabSearchCancel() {
    if (!this.currentTab) {
      meow(`No current tab found!`, 'meowTabBunch][currentTabSearchCancel', meowLevel.WARN);
      return;
    }
    this.currentTab.searchCancel();
  }
}
