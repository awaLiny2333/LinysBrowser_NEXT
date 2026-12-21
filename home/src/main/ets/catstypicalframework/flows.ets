/**
 * About hosts in multi window environment:
 *
 * ALL WINDOWS SHARE:
 * - meowAppHost
 * - meowManagedSettings
 * - meowResources
 * - meowBookmarkStash
 * - meowHistorian
 * - meowKeyboardMan
 *
 * Every window is expected to have one of each of the other classes:
 * - meowUiHost
 * - meowMisc
 * - meowLayout
 * - meowAvoid
 * - meowDialogManager
 * - meowWebDialogManager
 */

import { common, Configuration, ConfigurationConstant } from '@kit.AbilityKit';
import lazy { Want } from "@kit.AbilityKit";
import lazy { AppStorageV2, window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { defaultNewWindowAlias, getMySettings, isPreferRightHandFromSettings } from '../components/settings';
import { meowDawnloada } from '../hosts/app/downloads/classes/meowDawnloada';
import { meowBoardHolder } from '../hosts/app/scratchingboard/classes/meowBoardHolder';
import { meowTabsBunch } from '../hosts/app/tabs/classes/meowTabsBunch';
import { concatSearchWithEngine } from '../hosts/app/tabs/scripts/searchEngines';
import { startUpOptionFromSettings } from '../hosts/app/tabs/settings';
import { isOpenDialogType, meowDialogManager, openDialogRequestType } from '../hosts/system/dialogs/classes/meowDialogManager';
import { meowWebDialogManager } from '../hosts/system/dialogs/classes/meowWebDialogManager';
import { requestDialog } from '../hosts/system/dialogs/scripts/dialog';
import { meowResources } from '../hosts/system/resources/classes/meowResources';
import { meowUiHost } from '../hosts/system/windows/classes/meowUiHost';
import { getCreateMyApp } from '../hosts/system/windows/scripts/helpers';
import { generateTimeBasedWindowId } from '../hosts/system/windows/scripts/multiwindows';
import { meowBookmarkStash } from '../hosts/userdata/bookmarks/classes/meowBookmarkStash';
import { meowHistorian } from '../hosts/userdata/history/classes/meowHistorian';
import { meowKeyboardMan } from '../hosts/userdata/keyshortcuts/classes/meowKeyboardMan';
import { meowManagedSettings } from '../hosts/userdata/settings/classes/meowManagedSettings';
import { meowAvoid } from './hosts/meowAvoid';
import { meowLayout } from './hosts/meowLayout';
import { meowMisc } from './hosts/meowMisc';
import { listenCrash, meow, meowLevel } from './utils/catsLogger';
import { clearDirectory, ensureDirectoryExist, listFilesUnderDir, makeFilenameLegal, removeDir } from './utils/storage';
import { listenAvoid, listenFocus, listenFreeWindowMode, listenSmartReachability, listenWindowStatusChange, meowPx2vp, offAvoid, offFocus, offWindowStatusChange, setDecorHeight, setKeyboardAvoidResize, shortModeThreshold, updateAvoid, updateFreeWindowMode, updateNavigationIndicator, wideModeThreshold } from './utils/ui';

// CONSTANTS
const delayL0 = 80;
const delayL1 = 140;
const delayL2 = 300;

// Enums
/**
 * The sources of wants.
 */
export enum wantSource {
  ONCREATE = 'ONCREATE',
  RUNTIME = 'RUNTIME'
}

// Helpers

/**
 * Gets the proposed zone alias from a Want in a really safe way.
 * @param want The Want object.
 * @returns A string, the alias.
 */
function getZoneAliasFromWant(want: Want) {
  let wantZoneAlias = want.parameters?.zoneAlias;
  if (wantZoneAlias === undefined) {
    wantZoneAlias = '';
  } else {
    if (typeof wantZoneAlias === 'string') {
      if ((wantZoneAlias as string).length == 0) {
        return ''; // directly pass empty strings.
      }
    } else {
      // Not a string... How could this happen??
      wantZoneAlias = `${wantZoneAlias}`;
    }
    wantZoneAlias = makeFilenameLegal(wantZoneAlias as string, ''); // Safety insurance.
  }
  return wantZoneAlias as string;
}

// Flows

/**
 * Called on early on create, before everything.
 * Only put actions that doesn't use any performance here (Highly concurrent functions!)
 * @param context The context.
 * @returns the windowId.
 *
 * Jobs in this function are executed in the very first place of launch.
 * They should be either sync tasks,
 * or promises that takes long time to run that are NOT NECESSARY to the app's key functions.
 * For example starting to load the homepage wallpaper.
 */
export function earlyOnCreate(context: Context, launchWant: Want) {
  const myApp = getCreateMyApp();
  const paramWindowName = myApp.lastCreatedInstanceKey;
  meow(`paramWindowName found in myApp: [${paramWindowName}]!`, 'earlyOnCreate');

  // Determine window name
  let myWindowId = paramWindowName || generateTimeBasedWindowId();

  // Register window
  const isNewWindow = myApp.windowIds.length == 0;
  myApp.windowIds.push(myWindowId);

  // Shared hosts
  if (isNewWindow) {
    // Log
    meow(`IS NEW WINDOW!`, 'flow][earlyOnCreate', meowLevel.WARN);
    // Get filesDir
    const filesDir = context.filesDir;
    // init
    AppStorageV2.connect(meowBookmarkStash, () => new meowBookmarkStash(`${filesDir}/html_bookmarks.html`))!;
    AppStorageV2.connect(meowHistorian, () => new meowHistorian(`${filesDir}`))!;
    AppStorageV2.connect(meowKeyboardMan, () => new meowKeyboardMan())!;
    AppStorageV2.connect(meowManagedSettings, () => new meowManagedSettings(`${filesDir}/settings.json.browsercatsettings.txt`))!;
    AppStorageV2.connect(meowBoardHolder, () => new meowBoardHolder());
    AppStorageV2.connect(meowDawnloada, () => new meowDawnloada());
    const myResources = AppStorageV2.connect(meowResources, () => new meowResources(`${filesDir}/homepage_background_arrayBuffer`))!;
    myResources.loadBackgroundImage();
  }

  // Window private hosts
  // myUi
  const wantZoneAlias = getZoneAliasFromWant(launchWant);
  const workingDir = wantZoneAlias ? `${context.filesDir}/zones/${wantZoneAlias}` : `${context.filesDir}/continues/${myWindowId}`;
  AppStorageV2.connect(meowUiHost, `meowUiHost_${myWindowId}`, () => new meowUiHost(launchWant, myWindowId, workingDir))!;

  // Other
  AppStorageV2.connect(meowDialogManager, `meowDialogManager_${myWindowId}`, () => new meowDialogManager());
  AppStorageV2.connect(meowWebDialogManager, `meowWebDialogManager_${myWindowId}`, () => new meowWebDialogManager());
  AppStorageV2.connect(meowMisc, `meowMisc_${myWindowId}`, () => new meowMisc());
  AppStorageV2.connect(meowAvoid, `meowAvoid_${myWindowId}`, () => new meowAvoid());

  return myWindowId;
}

/**
 * Called on windowStageCreate, before everything.
 * @param context The context.
 *
 * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026 (zone first-window guard)
 * */
export async function earlyOnWindowStageCreate(context: Context) {
  const startTime = Date.now();
  const myApp = getCreateMyApp();
  const isNewWindow = myApp.windowIds.length == 1;
  const myWindowId = myApp.windowIds[myApp.windowIds.length - 1];

  // Environments
  const filesDir = context.filesDir;

  // Some other windows had done this already.
  if (!isNewWindow) {
    meow(`Skipped. (${Date.now() - startTime} ms)`, `earlyOnWindowStageCreate][${myWindowId}`, meowLevel.WARN);
    return;
  }

  // ONLY FOR NEW WINDOW (NEW LAUNCHES):

  // Ensure directory
  await Promise.all([
    getMySettings().initFrom(`${filesDir}/settings.json.browsercatsettings.txt`), // This can ONLY be initialized here as it requires async - await processing.
    ensureDirectoryExist(`${filesDir}/easylist`), // Ad blocker rules
    ensureDirectoryExist(`${filesDir}/faultlogs`), // fault logs
    ensureDirectoryExist(`${filesDir}/history`), // History chunk files
    ensureDirectoryExist(`${filesDir}/history-index`), // History index files
    ensureDirectoryExist(`${filesDir}/zones`), // Zones
    ensureDirectoryExist(`${context.filesDir}/continues`), // Last opened tabs
  ]);

  const myUi: meowUiHost = AppStorageV2.connect(meowUiHost, `meowUiHost_${myWindowId}`)!;

  // Zones are persistent workspaces: never adopt or clear continues for a zone first window.
  if (!myUi.isZone) {
    // CONTINUE
    const restoreLastTabs = startUpOptionFromSettings() == 'continue';
    if (!restoreLastTabs) {
      await clearDirectory(`${context.filesDir}/continues`);
    } else {
      // Find old [continues/${windowId}] directory
      const files = await listFilesUnderDir(`${context.filesDir}/continues`);
      if (files && files.length > 0) {
        const newWorkingDir = `${context.filesDir}/continues/${files[0]}`;
        myUi.workingDir = newWorkingDir;
        // Clear others
        // TODO: THIS IS NOT PERFECT FOR USER DATA RECOVERY. WE ARE LOSING DATA.
        for (let i = 1; i < files.length; i++) {
          await removeDir(`${context.filesDir}/continues/${files[i]}`);
          meow(`Removed old [continues/${files[i]}] directory.`, 'earlyOnWindowStageCreate', meowLevel.WARN);
        }
      }
    }
  }

  meow(`Finished in ${Date.now() - startTime} ms.`, 'earlyOnWindowStageCreate', meowLevel.WARN);
}

/**
 * Called immediately after windowStage.LoadContent, for EVERY WINDOW.
 * @param windowStage window.WindowStage
 * @param windowObj window.Window
 * @param context common.UIAbilityContext
 * */
export function onLoadContent(windowStage: window.WindowStage, windowObj: window.Window, context: common.UIAbilityContext) {
  const startTime = Date.now();
  const myApp = getCreateMyApp();
  const isNewWindow = myApp.windowIds.length == 1;
  const myWindowId = myApp.windowIds[myApp.windowIds.length - 1];

  // UI

  getCreateMyApp().reportWindowFocus(myWindowId);
  windowStage.setWindowRectAutoSave(true) // Enable window status auto save.
    .then(() => {
      meow('windowStage.setWindowRectAutoSave(true) Success!', 'init', meowLevel.INFO);
    })
    .catch((err: BusinessError) => {
      meow(`windowStage.setWindowRectAutoSave(true) Failed: ${err}`, 'init', meowLevel.ERROR);
    });
  try {
    windowObj.setImmersiveModeEnabledState(true); // Immersive
    meow('window.setImmersiveModeEnabledState(true) Success!', 'init', meowLevel.INFO);
  } catch (e) {
    meow(`window.setImmersiveModeEnabledState(true) Failed: ${e}`, 'init', meowLevel.ERROR);
  }
  try {
    windowObj.setWindowDecorVisible(false); // Disable title bar (status bar on phones & tablets)
  } catch (e) {
    meow(`window.setWindowDecorVisible(false) Failed: ${e}`, 'init', meowLevel.ERROR);
  }

  // SHARED HOSTS

  // Init myApp
  if (isNewWindow) {
    const dark = context.config.colorMode == ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    const smartReachabilitySaysWeShouldPreferRightHand = isPreferRightHandFromSettings(); // Set the value of myUi.smartReachabilitySaysWeShouldPreferRightHand here as a starting position for smart reachability.
    myApp.dark = dark;
    myApp.smartReachabilitySaysWeShouldPreferRightHand = smartReachabilitySaysWeShouldPreferRightHand;
    updateFreeWindowMode(context, windowObj);
  }

  // PRIVATE HOSTS

  // Init myUI
  const myUi: meowUiHost = AppStorageV2.connect(meowUiHost, `meowUiHost_${myWindowId}`)!;
  myUi.windowStage = windowStage;
  myUi.windowObj = windowObj;
  if (myUi.isZone) {
    // Get from want params.
    myUi.windowAlias = getZoneAliasFromWant(myUi.launchWant);
  } else {
    // Automatically grab the alias last time set. This has to be here instead of earlier processes because it requires the Settings to be initialized.
    myUi.windowAlias = defaultNewWindowAlias();
  }
  myUi.searchUnifyResult.url = concatSearchWithEngine('').result;

  // Init myLayout
  let width = 0;
  let height = 0;
  try {
    const rect: window.Rect = windowObj.getWindowProperties().windowRect;
    width = meowPx2vp(rect.width);
    height = meowPx2vp(rect.height);
  } catch (e) {
    meow(`windowObj.getWindowProperties().windowRect failed: ${e}`, 'init', meowLevel.ERROR);
  }
  const wideMode = width > wideModeThreshold;
  const shortMode = height < shortModeThreshold;
  AppStorageV2.connect(meowLayout, `meowLayout_${myWindowId}`, () => new meowLayout(wideMode, shortMode, width, height))!;

  // Init myAvoid
  updateAvoid(windowObj, myWindowId);

  // UI STATUSES

  // Tabs
  const mySettings = getMySettings();
  myUi.showTabs = mySettings.settingsData[22].value as boolean;
  myUi.sideAreaShrinkExpect = mySettings.settingsData[14].value as boolean;

  // Side bar
  if (wideMode) {
    myUi.showSidebar = mySettings.settingsData[82].value as boolean;
  } else {
    // Avoid showing both columns in non wide mode.
    if (!myUi.showTabs) {
      myUi.showSidebar = mySettings.settingsData[82].value as boolean;
    }
  }
  const selectedSidebarPage = mySettings.settingsData[83].value as string;
  myUi.sidebarPage = selectedSidebarPage || '';

  // TABS

  // Try for windowObj.getUIContext()
  try {
    AppStorageV2.connect(meowTabsBunch, `meowTabsBunch_${myWindowId}`, () => new meowTabsBunch(windowObj.getUIContext(), myUi));
  } catch (e) {
    meow(`meowTabsBunch_${myWindowId} failed: ${e}`, 'init', meowLevel.ERROR);
  }

  // Delayed execution, reduce launch time.
  setTimeout(() => {
    // Zones and tab states
    myUi.initWorkingDir().then(() => {
      onWant(myUi.launchWant, wantSource.ONCREATE); // Want
    });
  }, delayL1);
  // Listen for focus, window status (myUi) and avoid (myAvoid)
  // And other delayable jobs

  setTimeout(() => {
    // Listen
    listenWindowStatusChange(myWindowId); // Listen window status
    listenFocus(myWindowId);
    listenAvoid(myWindowId);
    // UI
    setKeyboardAvoidResize(windowObj);
    setDecorHeight(windowObj);
    updateNavigationIndicator(windowObj); // Navigation indicator
    myUi.updateWindowBackgroundColor();
    myUi.updateWindowTitle();
  }, delayL2);

  // SHARED USER DATA & LISTENERS

  if (isNewWindow) {

    // Delay to reduce I/O conjestion, and computing pressure.

    setTimeout(() => {
      // Load bookmarks
      let myMeowBookmarkStash = AppStorageV2.connect(meowBookmarkStash)!;
      myMeowBookmarkStash.loadFromDisk();
    }, delayL0);

    setTimeout(() => {
      // Init History
      let myMeowHistorian = AppStorageV2.connect(meowHistorian)!;
      myMeowHistorian.init();

      // Key shortcuts
      const myKey = AppStorageV2.connect(meowKeyboardMan)!;
      myKey.initFromSettings();

      // App level Listen
      listenFreeWindowMode(context);
      listenSmartReachability();
      listenCrash(`${context.filesDir}/faultlogs`);
    }, delayL2);
  }

  const myMisc = AppStorageV2.connect(meowMisc, `meowMisc_${myWindowId}`)!;
  meow(`Stage finished in ${Date.now() - startTime} ms, since Misc ${Date.now() - myMisc.launchStartTime} ms.`, `onLoadContent][${myWindowId}`, meowLevel.WARN);
}

/**
 * Called on want received. Handled by catstypicalframework.
 * @param want The want.
 */
export function onWant(want: Want, source: wantSource) {
  meow(`onWant! want info: ${JSON.stringify(want)}, source: ${source}`, 'init][onWant', meowLevel.INFO);

  // Process URL
  const shortcutUrl = want.parameters?.url as string;
  const uri = shortcutUrl || want.uri;
  if (uri) {
    const lastTabs = AppStorageV2.connect(meowTabsBunch, `meowTabsBunch_${getCreateMyApp().lastFocusedWindowId}`);
    lastTabs?.newTabWrapped(uri);
  }

  // Process target
  const landingTarget = want.parameters?.meowTarget as string;
  if (isOpenDialogType(landingTarget)) {
    const lastDialog = AppStorageV2.connect(meowDialogManager, `meowDialogManager_${getCreateMyApp().lastFocusedWindowId}`);
    if (lastDialog) {
      requestDialog(lastDialog, landingTarget as openDialogRequestType);
    }
  }
}

/**
 * Called on configuration update. Majorly used to update the color mode.
 * @param config The new configuration.
 */
export function onConfigUpdate(config: Configuration) {
  const myApp = getCreateMyApp();
  const newDark = config.colorMode == ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  if (myApp.dark != newDark) {
    myApp.dark = newDark;
    // Set all window background colors
    for (const id of myApp.windowIds) {
      const myUi = AppStorageV2.connect(meowUiHost, `meowUiHost_${id}`);
      if (myUi) {
        myUi.updateWindowBackgroundColor();
      }
    }
  }
}

/**
 * Called on onWindowStageWillDestroy.
 * @param windowStage The windowStage.
 */
export function onWindowStageWillDestroy(windowStage: window.WindowStage) {
  // Find the meowUiHost item.
  const myApp = getCreateMyApp();
  let targetUi: meowUiHost | undefined = undefined;
  for (const windowId of myApp.windowIds) {
    const myUi = AppStorageV2.connect(meowUiHost, `meowUiHost_${windowId}`);
    if (myUi && myUi.windowStage == windowStage) {
      meow(`I think window [${myUi.windowId}] is leaving us...`, 'onWindowStageWillDestroy', meowLevel.WARN);
      targetUi = myUi;
      break;
    }
  }

  if (targetUi) {
    offFocus(targetUi.windowObj!);
    offAvoid(targetUi.windowObj!);
    offWindowStatusChange(targetUi!.windowId);
    myApp.reportWindowClose(targetUi.windowId);
    targetUi.reportWindowClose();
  }
}
