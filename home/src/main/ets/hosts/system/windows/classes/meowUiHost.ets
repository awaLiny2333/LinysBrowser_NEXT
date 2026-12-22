import lazy { Want } from "@kit.AbilityKit";
import lazy { AppStorageV2, window } from "@kit.ArkUI";
import lazy { BusinessError } from "@kit.BasicServicesKit";
import { meowAvoid } from "../../../../catstypicalframework/hosts/meowAvoid";
import { meowLayout } from "../../../../catstypicalframework/hosts/meowLayout";
import { meowMisc } from "../../../../catstypicalframework/hosts/meowMisc";
import lazy { meow, meowLevel } from "../../../../catstypicalframework/utils/catsLogger";
import lazy { ensureDirectoryExist, makeFilenameLegal, removeDir, renameFolder } from "../../../../catstypicalframework/utils/storage";
import { tokenize } from "../../../../catstypicalframework/utils/strings";
import lazy { updateNavigationIndicator } from "../../../../catstypicalframework/utils/ui";
import { getKeywordEntries, UnifiedDestinationResult, UnifiedDestinationResultType, unifyDestination } from "../../../../catstypicalframework/utils/url";
import { meowThemeColorType, UnifiedButtonsType } from "../../../../components/constants";
import { addressBarId } from "../../../../components/parts/Homepage/addressBar/MeowAddressBar";
import { defaultAnimation, getColor, isTabsStyleVertical, maxSuggestionsBookmark, maxSuggestionsHistory, showWindowTitle, sideAreaShrinkAuto, sidebarButtons, useEffects, webBackBack, webBackEsc, windowTitleOnAddressBar } from "../../../../components/settings";
import { meowTabsBunch } from "../../../app/tabs/classes/meowTabsBunch";
import lazy { concatSearchWithEngine } from "../../../app/tabs/scripts/searchEngines";
import { startUpOptionFromSettings, userHomeUrl, userNewTabUrl } from "../../../app/tabs/settings";
import lazy { meowBookmarkItem } from "../../../userdata/bookmarks/classes/meowBookmarkItem";
import lazy { meowBookmarkStash } from "../../../userdata/bookmarks/classes/meowBookmarkStash";
import lazy { meowHistorian } from "../../../userdata/history/classes/meowHistorian";
import lazy { meowHistoryEntry } from "../../../userdata/history/classes/meowHistoryEntry";
import lazy { meowDialogManager } from "../../dialogs/classes/meowDialogManager";
import lazy { meowWebDialogManager } from "../../dialogs/classes/meowWebDialogManager";
import lazy { AddressBarStatuses } from "../scripts/addressBarStatuses";
import lazy { getCreateMyApp } from "../scripts/helpers";
import lazy { meowAppMessage } from "./meowAppMessage";

/** A missed drag-end callback must not leave the drag UI stuck forever. */
const dragUiWatchdogMs = 8000;

/**
 * The drag-UI role of a drop target. Components only declare which kind of area
 * they are; meowUiHost owns all hover / side-area / bookmark-column transitions.
 *
 * - ROOT / SIDE_AREA / ADDRESS_BAR: scratchboard drop areas that show the prompt.
 * - HORIZONTAL_TABS / VERTICAL_TABS / BOOKMARK_COLUMN_IN_DIALOG / BOOKMARK_COLUMN_IN_SIDE:
 *   business drop targets.
 * - PLAIN_SIDEAREA_OUTSIDE / PLAIN_SIDEAREA_INSIDE: ordinary drop targets (Web, inputs) that only
 *   clear drag UI; INSIDE keeps the side-area block so nested targets do not
 *   collapse the side area while the drag is still inside it.
 */
export enum meowDragArea {
  ROOT = 'root',
  SIDE_AREA = 'side-area',
  ADDRESS_BAR = 'address-bar',
  HORIZONTAL_TABS = 'horizontal-tabs',
  VERTICAL_TABS = 'vertical-tabs',
  BOOKMARK_COLUMN_IN_DIALOG = 'bookmark-column-in-dialog',
  BOOKMARK_COLUMN_IN_SIDE = 'bookmark-column-in-side',
  PLAIN_SIDEAREA_OUTSIDE = 'plain-sidearea-outside',
  PLAIN_SIDEAREA_INSIDE = 'plain-sidearea-inside'
}

/**
 * The statuses that are limited to the current window only.
 */
@ObservedV2
export class meowUiHost {
  // Window info
  @Trace windowId: string;
  @Trace windowAlias: string = '';
  @Trace windowObj: window.Window | undefined;
  @Trace windowStage: window.WindowStage | undefined;
  @Trace workingDir: string; // TODO: Should be changed after setting ON / OFF being a zone.
  @Trace isZone: boolean = false;
  // Wants
  launchWant: Want;
  // UI
  @Trace windowFocused: boolean = true;
  @Trace pin: boolean = false;
  @Trace orientation: window.Orientation = window.Orientation.AUTO_ROTATION_RESTRICTED;
  @Trace fullscreenStatus: meowUiFullscreenStatus = meowUiFullscreenStatus.NONE;
  @Trace webFullscreenHandler: FullScreenExitHandler | undefined = undefined;
  @Trace showMore: boolean = false;
  @Trace dropHover: boolean = false;
  dropHoverFlipTimeoutId: number | undefined = undefined;
  /** Bookmark folder currently hovered by a drag. Centralized so every drag-end path can clear it. */
  @Trace bookmarkDragHover: meowBookmarkItem | undefined = undefined;
  /** Whether a dragged tab is currently hovering a tab bar (shows the tab-adoption prompt). */
  @Trace tabBarDragHover: boolean = false;
  dragUiWatchdogTimeoutId: number | undefined = undefined;
  private dragUiEpoch: number = 0;
  @Trace showAddressBarOverlay: boolean = false;
  addressBarOverlayReShowTimeoutId: number | undefined = undefined;
  @Trace tabsSelectingSleep: boolean = false; // Whether is selecting tabs to be put into sleep.
  // Side area
  @Trace showTabs: boolean = false;
  @Trace sidebarPage: string = UnifiedButtonsType.HISTORIES;
  @Trace showSidebar: boolean = false;
  @Trace sideAreaWidth: number = 0; // The side area includes all things (Vertical tabs, side bar panels)
  @Trace sideAreaShrinkBlock_menu: boolean = false; // When this is true, the side area should NOT auto shrink. This is currently only used by the sidebar button editor.
  @Trace sideAreaShrinkBlock_drag: boolean = false;
  @Trace sideAreaShrinkExpect: boolean = false;
  sideAreaHoverTimeoutId: number | undefined = undefined;
  // Search & Address bar
  @Trace addressBarContentMajor: string = ''; // The contents in the address bar.
  @Trace addressBarContentCurrentField: string = ''; // The currently focused field / TextInput content. Majorly used for suggesting things.
  @Trace searchUnifyResult: UnifiedDestinationResult = { url: '', type: UnifiedDestinationResultType.URL_SCHEMED }; // this empty url is filled in flow.
  @Trace searchKeywordEntries: [string, string][] = [];
  @Trace searchKeywordEntriesExpanded: boolean = false;
  @Trace addressBarPreferHttps: boolean = false;
  @Trace addressBarFocused: boolean = false;
  @Trace addressBarStatus: AddressBarStatuses = AddressBarStatuses.NO_SHIFT;
  addressBarBlurTimeoutId: number | undefined = undefined;
  // In-page search
  @Trace inPageSearchShow: boolean = false;
  // Suggesting
  @Trace suggestionsHistories: meowHistoryEntry[] = [];
  @Trace suggestionsBookmarks: meowBookmarkItem[] = [];
  suggestionsRefreshTimeoutId: number | undefined = undefined;
  suggestionsRefreshId: number = 0; // To keep suggestions up to date. By tracking this ID, we can abandon outdated / delayed suggestion results.
  // Settings
  @Trace isExportingData: boolean = false;
  // MeowBookmarksPanel
  @Trace openedStack: meowBookmarkItem[] = [];
  @Trace openedIndexOfLevels: (meowBookmarkItem | undefined)[] = [];
  // Messaging
  @Trace localMessageTunnel: meowAppMessage | undefined = undefined; // The great tunnel for local window messaging! *TEMPORARY* but often NOT cleared after reception.

  constructor(want: Want, windowId: string, workingDirectory: string) {
    this.launchWant = want;
    this.windowId = windowId;
    this.workingDir = workingDirectory;
    // Determine isZone
    const paths = workingDirectory.split('/');
    paths.pop(); // Zone alias name, should be == windowId
    this.isZone = paths.pop() == 'zones'; // The zones folder name.
  }

  // Cached per-window host accessors (lazy-init avoids repeated AppStorageV2.connect)
  private _$myDialog?: meowDialogManager;
  private _$myWebDialog?: meowWebDialogManager;
  private _$myTabs?: meowTabsBunch;
  private _$myLayout?: meowLayout;
  private _$myAvoid?: meowAvoid;
  private _$myMisc?: meowMisc;

  get myDialog() {
    return this._$myDialog ??= AppStorageV2.connect(meowDialogManager, `meowDialogManager_${this.windowId}`)!;
  }

  get myWebDialog() {
    return this._$myWebDialog ??= AppStorageV2.connect(meowWebDialogManager, `meowWebDialogManager_${this.windowId}`)!;
  }

  get myTabs() {
    return this._$myTabs ??= AppStorageV2.connect(meowTabsBunch, `meowTabsBunch_${this.windowId}`)!;
  }

  get myLayout() {
    return this._$myLayout ??= AppStorageV2.connect(meowLayout, `meowLayout_${this.windowId}`)!;
  }

  get myAvoid() {
    return this._$myAvoid ??= AppStorageV2.connect(meowAvoid, `meowAvoid_${this.windowId}`)!;
  }

  get myMisc() {
    return this._$myMisc ??= AppStorageV2.connect(meowMisc, `meowMisc_${this.windowId}`)!;
  }

  /**
   * In free window mode, and title top (major) area is empty, and is in wide mode then is true.
   */
  get titleTopCanShift() {
    return this.titleTopEmpty && getCreateMyApp().freeWindow && this.myLayout.wideMode;
  }

  /**
   * Whether there is nothing in the major title top area.
   */
  get titleTopEmpty() {
    if (windowTitleOnAddressBar() || !showWindowTitle(this)) {
      return true;
    } else {
      return false;
    }
  }

  /**
   * Whether to show vertical tabs.
   */
  get showingVerticalTabs() {
    return this.showTabs && isTabsStyleVertical(this);
  }

  /**
   * Whether the side area is shrunk. Takes the blocker into consideration.
   */
  get sideAreaShrunkSummarized() {
    return this.sideAreaShrinkExpect && !this.sideAreaShrinkBlock_menu && !this.sideAreaShrinkBlock_drag;
  }

  /**
   * Whether the side area is blocked from shrinking.
   * E.g. dragging something over the area, or the edit menu of a button is opened.
   */
  get sideAreaShrunkBlocked() {
    return this.sideAreaShrinkBlock_menu || this.sideAreaShrinkBlock_drag;
  }

  /**
   * Switches this window's sidebar to the scratching board when the scratch
   * board is one of the configured sidebar buttons. Called whenever something
   * is dropped into the scratching board.
   */
  showScratchingBoardIfConfigured() {
    for (const button of sidebarButtons()) {
      if (button[1] == UnifiedButtonsType.SCRATCHING_BOARD) {
        if (this.sidebarPage !== UnifiedButtonsType.SCRATCHING_BOARD) {
          animateToImmediately(defaultAnimation(), () => {
            this.sidebarPage = UnifiedButtonsType.SCRATCHING_BOARD;
          });
        }
        return;
      }
    }
  }

  // Drag UI state

  /**
   * Whether any drag-only UI state is currently active in this window.
   */
  get hasDragUiState() {
    return this.dropHover || this.sideAreaShrinkBlock_drag || this.bookmarkDragHover !== undefined || this.tabBarDragHover;
  }

  /**
   * Whether the current drag is a tab drag. The tab bar sets the app-wide tab
   * tunnel on drag start. Checking that the tab still belongs to an open source
   * window keeps a stale tunnel from showing tab-adoption prompts.
   */
  get dropHoverIsTabDrag() {
    const tabInfo = getCreateMyApp().dataTunnelForTabs;
    if (tabInfo === undefined) {
      return false;
    }
    try {
      const source = tabInfo.myUi;
      return getCreateMyApp().windowIds.indexOf(source.windowId) >= 0
        && source.myTabs.tabs.indexOf(tabInfo) >= 0;
    } catch (e) {
      return false;
    }
  }

  // Drag area lifecycle

  /**
   * Handles a drag entering the given kind of drop area.
   */
  dragAreaEnter(area: meowDragArea, bookmarkFolder?: meowBookmarkItem) {
    switch (area) {
      case meowDragArea.ROOT:
        this.setSideAreaDragBlock(false);
        this.setTabBarDragHover(false);
        this.resumeSideAreaAutoShrink();
        this.scheduleDropHover(true);
        break;
      case meowDragArea.SIDE_AREA:
        this.setSideAreaDragBlock(true);
        this.setTabBarDragHover(false);
        this.scheduleDropHover(true);
        break;
      case meowDragArea.ADDRESS_BAR:
        this.setSideAreaDragBlock(false);
        this.setTabBarDragHover(false);
        this.resumeSideAreaAutoShrink();
        this.setBookmarkDragHover(undefined);
        this.scheduleDropHover(true, 0);
        break;
      case meowDragArea.HORIZONTAL_TABS:
        this.clearDragUi(`${area}-enter`, false, true);
        this.setTabBarDragHover(this.dropHoverIsTabDrag);
        break;
      case meowDragArea.PLAIN_SIDEAREA_OUTSIDE:
        this.clearDragUi(`${area}-enter`);
        break;
      case meowDragArea.VERTICAL_TABS:
        this.setSideAreaDragBlock(true);
        this.scheduleDropHover(false, 0);
        this.setBookmarkDragHover(undefined);
        this.setTabBarDragHover(this.dropHoverIsTabDrag);
        break;
      case meowDragArea.BOOKMARK_COLUMN_IN_DIALOG:
        this.setSideAreaDragBlock(false);
        this.setTabBarDragHover(false);
        this.resumeSideAreaAutoShrink();
        this.setBookmarkDragHover(bookmarkFolder);
        this.scheduleDropHover(false, 0);
        break;
      case meowDragArea.BOOKMARK_COLUMN_IN_SIDE:
        this.setSideAreaDragBlock(true);
        this.setTabBarDragHover(false);
        this.setBookmarkDragHover(bookmarkFolder);
        this.scheduleDropHover(false, 0);
        break;
      case meowDragArea.PLAIN_SIDEAREA_INSIDE:
        // A plain target inside the side area (e.g. the sidebar's custom Web).
        // It has no drag-area state of its own, so establish the block here and
        // cancel any pending auto-shrink from an earlier outside target.
        this.setSideAreaDragBlock(true);
        this.clearDragHover(`${area}-enter`);
        break;
    }
  }

  /**
   * Refreshes the drag UI while the pointer keeps moving over the area. Also
   * re-asserts the area's state after a watchdog timeout.
   */
  dragAreaMove(area: meowDragArea, bookmarkFolder?: meowBookmarkItem) {
    switch (area) {
      case meowDragArea.ROOT:
        this.setSideAreaDragBlock(false);
        this.setTabBarDragHover(false);
        this.scheduleDropHover(true, 0);
        break;
      case meowDragArea.SIDE_AREA:
        this.setSideAreaDragBlock(true);
        this.setTabBarDragHover(false);
        this.scheduleDropHover(true, 0);
        break;
      case meowDragArea.ADDRESS_BAR:
        this.setSideAreaDragBlock(false);
        this.setTabBarDragHover(false);
        this.setBookmarkDragHover(undefined);
        this.scheduleDropHover(true, 0);
        break;
      case meowDragArea.HORIZONTAL_TABS:
        this.setTabBarDragHover(this.dropHoverIsTabDrag);
        break;
      case meowDragArea.VERTICAL_TABS:
        this.setSideAreaDragBlock(true);
        this.setTabBarDragHover(this.dropHoverIsTabDrag);
        this.scheduleDropHover(false, 0);
        break;
      case meowDragArea.BOOKMARK_COLUMN_IN_DIALOG:
        this.setSideAreaDragBlock(false);
        this.setTabBarDragHover(false);
        this.setBookmarkDragHover(bookmarkFolder);
        this.scheduleDropHover(false, 0);
        break;
      case meowDragArea.BOOKMARK_COLUMN_IN_SIDE:
        this.setSideAreaDragBlock(true);
        this.setTabBarDragHover(false);
        this.setBookmarkDragHover(bookmarkFolder);
        this.scheduleDropHover(false, 0);
        break;
      case meowDragArea.PLAIN_SIDEAREA_INSIDE:
        this.setSideAreaDragBlock(true);
        this.clearDragHover(`${area}-move`);
        break;
      default:
        break;
    }
  }

  /**
   * Handles a drag leaving the given kind of drop area. If bookmarkFolder is
   * provided for a bookmark column, the leave is only processed when that
   * folder is still the hovered column.
   */
  dragAreaLeave(area: meowDragArea, bookmarkFolder?: meowBookmarkItem) {
    switch (area) {
      case meowDragArea.ROOT:
      case meowDragArea.ADDRESS_BAR:
        this.setTabBarDragHover(false);
        this.scheduleDropHover(false);
        break;
      case meowDragArea.SIDE_AREA:
        this.setSideAreaDragBlock(false);
        this.setTabBarDragHover(false);
        // Leaving the side area resumes auto-shrink expectation. This matters
        // when the drag ends outside without a drop, or when the next target
        // does not call setSideAreaHover(false) itself.
        this.resumeSideAreaAutoShrink();
        this.scheduleDropHover(false);
        break;
      case meowDragArea.HORIZONTAL_TABS:
      case meowDragArea.PLAIN_SIDEAREA_OUTSIDE:
        this.clearDragUi(`${area}-leave`);
        break;
      case meowDragArea.VERTICAL_TABS:
        this.clearDragHover(`${area}-leave`);
        this.scheduleDropHover(false);
        break;
      case meowDragArea.BOOKMARK_COLUMN_IN_DIALOG:
      case meowDragArea.BOOKMARK_COLUMN_IN_SIDE:
        if (bookmarkFolder !== undefined && this.bookmarkDragHover !== bookmarkFolder) {
          return;
        }
        this.clearDragHover(`${area}-leave`);
        this.scheduleDropHover(false);
        break;
      case meowDragArea.PLAIN_SIDEAREA_INSIDE:
        this.setSideAreaDragBlock(false);
        this.clearDragHover(`${area}-leave`);
        this.resumeSideAreaAutoShrink();
        this.scheduleDropHover(false);
        break;
    }
  }

  /**
   * Clears drag UI when a drop happens. Side-area drops (including vertical
   * tabs and bookmark columns inside the sidebar) keep the side area expanded.
   */
  dragAreaDrop(area: meowDragArea) {
    const reason = `${area}-drop`;
    const keepSideAreaExpanded = area == meowDragArea.SIDE_AREA || area == meowDragArea.VERTICAL_TABS
      || area == meowDragArea.BOOKMARK_COLUMN_IN_SIDE || area == meowDragArea.PLAIN_SIDEAREA_INSIDE;
    // Clear the other windows first, then this window exactly once with its
    // final side-area expectation, so we do not flash between two targets.
    endDragUiInAllWindows(reason, this.windowId);
    this.clearDragUi(reason, keepSideAreaExpanded);
  }

  /**
   * Starts a drag whose source is inside the side area (tabs / bookmarks) and
   * must not let the side area auto-shrink while dragging.
   */
  startDragFromSideArea() {
    this.setSideAreaDragBlock(true);
  }

  /**
   * Handles pointer hover over the side area for auto-shrink. During a drag the
   * side-area block wins; otherwise the side area expands on hover and shrinks
   * shortly after the pointer leaves.
   */
  setSideAreaHover(isHover: boolean) {
    if (!sideAreaShrinkAuto()) {
      return;
    }
    clearTimeout(this.sideAreaHoverTimeoutId);
    this.sideAreaHoverTimeoutId = undefined;
    if (isHover) {
      animateToImmediately(defaultAnimation(), () => {
        this.sideAreaShrinkExpect = false;
      });
    } else {
      if (this.sideAreaShrinkBlock_drag) {
        return;
      }
      this.sideAreaHoverTimeoutId = setTimeout(() => {
        this.sideAreaHoverTimeoutId = undefined;
        animateToImmediately(defaultAnimation(), () => {
          this.sideAreaShrinkExpect = true;
        });
      }, 10);
    }
  }

  /**
   * Schedules the side area to shrink after a drag has left it or moved to a
   * target outside it. Unlike setSideAreaHover(false), this does not depend on
   * the drag block having already been cleared: the block is set/cleared inside
   * animateToImmediately, whose closure can be deferred while layouting.
   * A new drag target inside the side area cancels this timeout via
   * setSideAreaDragBlock(true).
   */
  private resumeSideAreaAutoShrink() {
    if (!sideAreaShrinkAuto()) {
      return;
    }
    clearTimeout(this.sideAreaHoverTimeoutId);
    this.sideAreaHoverTimeoutId = setTimeout(() => {
      this.sideAreaHoverTimeoutId = undefined;
      animateToImmediately(defaultAnimation(), () => {
        this.sideAreaShrinkExpect = true;
      });
      }, 10);
  }

  // Low-level drag UI state

  /**
   * Schedules dropHover after a short debounce. The epoch guard makes sure a
   * timer that was scheduled before clearDragUi() cannot resurrect the state.
   */
  scheduleDropHover(show: boolean, delayMs: number = 10) {
    clearTimeout(this.dropHoverFlipTimeoutId);
    this.dropHoverFlipTimeoutId = undefined;
    if (delayMs <= 0) {
      this.applyDropHover(show);
      return;
    }
    const epoch = this.dragUiEpoch;
    this.dropHoverFlipTimeoutId = setTimeout(() => {
      this.dropHoverFlipTimeoutId = undefined;
      if (epoch !== this.dragUiEpoch) {
        return;
      }
      this.applyDropHover(show);
    }, delayMs);
  }

  private applyDropHover(show: boolean) {
    if (this.dropHover !== show) {
      animateToImmediately(defaultAnimation(), () => {
        this.dropHover = show;
      });
    }
    if (show) {
      this.armDragUiWatchdog();
    } else if (!this.hasDragUiState) {
      this.disarmDragUiWatchdog();
    }
  }

  /**
   * Blocks side-area auto shrink while something is dragged over/from the side area.
   * Passing false never clears dropHover or bookmark hover; those have their own paths.
   */
  setSideAreaDragBlock(blocked: boolean) {
    if (this.sideAreaShrinkBlock_drag !== blocked) {
      animateToImmediately(defaultAnimation(), () => {
        this.sideAreaShrinkBlock_drag = blocked;
      });
    }
    if (blocked) {
      // The pointer is inside the side area; an auto-shrink scheduled by a
      // preceding hover exit must not fire while the drag is still over it.
      clearTimeout(this.sideAreaHoverTimeoutId);
      this.sideAreaHoverTimeoutId = undefined;
      this.armDragUiWatchdog();
    } else if (!this.hasDragUiState) {
      this.disarmDragUiWatchdog();
    }
  }

  /**
   * Marks the bookmark folder currently under a drag. Null clears.
   */
  setBookmarkDragHover(folder: meowBookmarkItem | undefined) {
    if (this.bookmarkDragHover !== folder) {
      animateToImmediately(defaultAnimation(), () => {
        this.bookmarkDragHover = folder;
      });
    }
    if (folder !== undefined) {
      this.armDragUiWatchdog();
    } else if (!this.hasDragUiState) {
      this.disarmDragUiWatchdog();
    }
  }

  /**
   * Shows/hides the tab-adoption prompt while a dragged tab hovers a tab bar.
   */
  setTabBarDragHover(show: boolean) {
    if (this.tabBarDragHover !== show) {
      animateToImmediately(defaultAnimation(), () => {
        this.tabBarDragHover = show;
      });
    }
    if (show) {
      this.armDragUiWatchdog();
    } else if (!this.hasDragUiState) {
      this.disarmDragUiWatchdog();
    }
  }

  /**
   * Failsafe for missed onDragLeave / onDrop / onDragEnd callbacks. Every move
   * over a valid drop area refreshes this timer; if the drag silently vanished,
   * the stale UI state is cleared instead of sticking forever.
   */
  armDragUiWatchdog() {
    if (!this.hasDragUiState) {
      return;
    }
    clearTimeout(this.dragUiWatchdogTimeoutId);
    const epoch = this.dragUiEpoch;
    this.dragUiWatchdogTimeoutId = setTimeout(() => {
      this.dragUiWatchdogTimeoutId = undefined;
      if (epoch !== this.dragUiEpoch || !this.hasDragUiState) {
        return;
      }
      meow(`Drag UI watchdog expired; clearing stale drag state.`, `meowUiHost][${this.windowId}][dragUiWatchdog]`, meowLevel.WARN);
      // If the side-area block was active, keep the side area expanded rather
      // than collapsing it under a drag that may still be in progress. A
      // root-only hover timeout must not touch side-area shrink state.
      this.clearDragUi('watchdog', this.sideAreaShrinkBlock_drag);
    }, dragUiWatchdogMs);
  }

  private disarmDragUiWatchdog() {
    clearTimeout(this.dragUiWatchdogTimeoutId);
    this.dragUiWatchdogTimeoutId = undefined;
  }

  /**
   * Idempotently clears drag-only UI state in this window.
   *
   * MUST be called on drop, drag end, cancellation, and window teardown.
   * All timers owned by the drag UI are cancelled, and the epoch prevents late
   * callbacks from setting the state again.
   *
   * @param resetSideAreaShrinkExpect Keep the side area expanded after clearing.
   * @param keepTabBarDragHover Leave the tab-bar prompt flag for the caller to
   *        re-set immediately (used when entering the horizontal tab bar).
   */
  clearDragUi(reason: string, resetSideAreaShrinkExpect: boolean = false, keepTabBarDragHover: boolean = false) {
    const hadDragUiState = this.hasDragUiState || this.dropHoverFlipTimeoutId !== undefined;
    const wasSideBlocked = this.sideAreaShrinkBlock_drag;
    this.dragUiEpoch++;
    clearTimeout(this.dropHoverFlipTimeoutId);
    this.dropHoverFlipTimeoutId = undefined;
    this.disarmDragUiWatchdog();
    const nextSideAreaShrinkExpect = resetSideAreaShrinkExpect
      ? false
      : (wasSideBlocked && sideAreaShrinkAuto() && !this.sideAreaShrinkBlock_menu ? true : this.sideAreaShrinkExpect);
    animateToImmediately(defaultAnimation(), () => {
      this.dropHover = false;
      if (!keepTabBarDragHover) {
        this.tabBarDragHover = false;
      }
      this.sideAreaShrinkBlock_drag = false;
      this.bookmarkDragHover = undefined;
      this.sideAreaShrinkExpect = nextSideAreaShrinkExpect;
    });
    if (resetSideAreaShrinkExpect) {
      clearTimeout(this.sideAreaHoverTimeoutId);
      this.sideAreaHoverTimeoutId = undefined;
    }
    if (hadDragUiState) {
      meow(`Cleared drag UI state (${reason}).`, `meowUiHost][${this.windowId}][dragUi]`, meowLevel.INFO);
    }
  }

  /**
   * Clears only drop-hover and bookmark-column hover. The side-area
   * block/auto-shrink state is preserved: a TextInput or MooSoloWeb nested in
   * the side area must not make the side area collapse while the drag is still
   * inside it. Targets outside the side area clear the block via clearDragUi.
   */
  clearDragHover(reason: string) {
    const hadDragHover = this.dropHover || this.bookmarkDragHover !== undefined || this.tabBarDragHover || this.dropHoverFlipTimeoutId !== undefined;
    this.dragUiEpoch++;
    clearTimeout(this.dropHoverFlipTimeoutId);
    this.dropHoverFlipTimeoutId = undefined;
    animateToImmediately(defaultAnimation(), () => {
      this.dropHover = false;
      this.tabBarDragHover = false;
      this.bookmarkDragHover = undefined;
    });
    if (this.hasDragUiState) {
      this.armDragUiWatchdog();
    } else {
      this.disarmDragUiWatchdog();
    }
    if (hadDragHover) {
      meow(`Cleared drag hover (${reason}).`, `meowUiHost][${this.windowId}][dragUi]`, meowLevel.INFO);
    }
  }

  // Methods

  /**
   * Ensures the working directory exist and determines if isZone.
   *
   * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026 (zone restore policy)
   */
  async initWorkingDir() {
    const alreadyExist = await ensureDirectoryExist(this.workingDir); // Opened tabs for this window.
    meow(`Ensured directory [${this.workingDir}]. isZone = [${this.isZone}]. alreadyExist = [${alreadyExist}].`, `meowUiHost][initWorkingDir][${this.windowId}`, meowLevel.WARN);

    // Zones are persistent workspaces: always restore their own tab state,
    // regardless of the global start-up option. An empty zone stays empty.
    if (this.isZone) {
      await this.myTabs.loadAllStatesFromDir(this.workingDir);
      return;
    }

    // Load something for normal windows.
    const startUpOption = startUpOptionFromSettings();
    if (startUpOption == 'continue') {
      await this.myTabs.loadAllStatesFromDir(this.workingDir);
    } else if (startUpOption == 'home') {
      await this.myTabs.newTabWrapped(userHomeUrl());
    } else if (startUpOption == 'new tab') {
      await this.myTabs.newTabWrapped(userNewTabUrl());
    } else {
      // Do nothing
    }
  }

  /**
   * The universal go back action on this window.
   * @param source The source of the go back action.
   * @returns Whether ANY action was performed.
   */
  goBackUni(source: meowUiGoBackSource, uiContext: UIContext) {

    // Close dialogs.
    if (!this.myDialog.isEmpty()) {
      this.myDialog.requestCloseTop();
      return true;
    }
    if (this.myTabs.currentTab && this.myWebDialog.closeTopForTab(this.myTabs.currentTab)) {
      return true;
    }

    const inFullscreen = this.fullscreenStatus != meowUiFullscreenStatus.NONE;
    if (inFullscreen) {
      this.fullscreenExit();
      return true;
    }

    // Back in web.
    if (source == meowUiGoBackSource.ESC) {
      if (webBackEsc()) {
        if (this.goBackWeb()) {
          return true;
        }
      }
    } else if (source == meowUiGoBackSource.BACK) {
      if (webBackBack()) {
        if (this.goBackWeb()) {
          return true;
        }
      }
    }

    // Back in BrowserCat UI.

    if (this.addressBarFocused) {
      this.requestAddressBarBlur(uiContext);
      return true;
    }

    if (this.showMore) {
      animateToImmediately(defaultAnimation(), () => {
        this.showMore = false;
      });
      return true;
    }

    // Have side area ENABLED & AUTOSHRINK & EXPANDED & NOT BLOCKED
    if ((this.showSidebar || this.showingVerticalTabs) && sideAreaShrinkAuto() && !this.sideAreaShrinkExpect && !this.sideAreaShrinkBlock_menu) {
      animateToImmediately(defaultAnimation(), () => {
        this.sideAreaShrinkExpect = true;
      });
      meow(`Auto shrink vertical tabs.`, 'goBackUni');
      return true;
    }

    // In-page search
    if (this.inPageSearchShow) {
      this.myTabs.currentTabSearchCancel();
      animateToImmediately(defaultAnimation(), () => {
        this.inPageSearchShow = false;
      });
      return true;
    }

    return false;
  }

  /**
   * Go backwards in web.
   * @returns if go back is successful. E.g. if there is no backward page, then we cannot go back, return false.
   * @author DeepSeek Harness (4.1 Flash 1214) @ Dec 19 2026 (require a current tab)
   */
  private goBackWeb() {
    // A window can have tabs while currentTab is undefined (for example all
    // tabs are asleep), or currentTab may point at a tab without a controller
    // while a sleep/switch is in flight. There is no current page to go back or close.
    if (!this.myTabs.currentTab?.controller) {
      return false;
    }
    const tabBackSuccessful = this.myTabs.goBackCurrent();
    if (tabBackSuccessful) {
      return true;
    }
    // Try close tab
    this.myTabs.closeCurrent();
    return true;
  }

  // WINDOW

  /**
   * Does the cleaning jobs of this window. Is the very last method called in the window's life.
   * Removes the working directory if not isZone.
   * And destroys the web nodes, and clears hosts from AppStorageV2.
   */
  async reportWindowClose() {
    meow(`Window [${this.windowId}] closed.`, `meowUiHost][reportWindowClose][${this.windowId}`, meowLevel.WARN);
    const isLastWindow = getCreateMyApp().windowIds.length == 0;
    const nextTimeNeed = startUpOptionFromSettings() == 'continue';

    // A closing window must not leave its dragged tab in the app-wide tunnel,
    // or a later drag would be mistaken for a tab drag.
    const draggedTab = getCreateMyApp().dataTunnelForTabs;
    if (draggedTab !== undefined && draggedTab.myUi === this) {
      getCreateMyApp().dataTunnelForTabs = undefined;
    }

    // Drop all drag-only UI state and timers before this window disappears.
    this.clearDragUi('window-close');
    clearTimeout(this.sideAreaHoverTimeoutId);
    this.sideAreaHoverTimeoutId = undefined;

    // Web dialogs that have not been handled must call their ArkWeb callbacks before the Web nodes are destroyed.
    this.myWebDialog.cancelAll();

    // Web nodes
    this.myTabs.requestDestroy();

    // Remove if is either one of:
    // 1. Not ZONE && not last window
    // 2. Not ZONE && (IS last window &&) not next time need
    if (!this.isZone && (!isLastWindow || !nextTimeNeed)) {
      await removeDir(this.workingDir);
      meow(`Removed directory [${this.workingDir}]. isLastWindow = [${isLastWindow}], nextTimeNeed = [${nextTimeNeed}].`, `meowUiHost][reportWindowClose][${this.windowId}`, meowLevel.WARN);
    } else {
      // Is a zone, or is the last non-zone but next time need.
      // Remove nothing.

      // These doesn't seem to work as intended... :(
      // Sometimes they are not triggered?
      // meow(`About to save all webStates to disk!`, `meowUiHost][reportWindowClose][${this.windowId}`, meowLevel.WARN);
      // await Promise.all(this.myTabs.tabs.map((tab): Promise<boolean> => tab.saveWebState()));
    }

    // Clear timeouts
    clearTimeout(this.dropHoverFlipTimeoutId);
    clearTimeout(this.dragUiWatchdogTimeoutId);
    clearTimeout(this.sideAreaHoverTimeoutId);
    clearTimeout(this.addressBarOverlayReShowTimeoutId);
    clearTimeout(this.addressBarBlurTimeoutId);
    clearTimeout(this.suggestionsRefreshTimeoutId);

    // Clear from AppStorageV2
    AppStorageV2.remove(`meowTabsBunch_${this.windowId}`);
    AppStorageV2.remove(`meowLayout_${this.windowId}`);
    AppStorageV2.remove(`meowAvoid_${this.windowId}`);
    AppStorageV2.remove(`meowMisc_${this.windowId}`);
    AppStorageV2.remove(`meowDialogManager_${this.windowId}`);
    AppStorageV2.remove(`meowWebDialogManager_${this.windowId}`);
    AppStorageV2.remove(`meowUiHost_${this.windowId}`);
  }

  /**
   * Update the window title.
   */
  async updateWindowTitle() {
    const alias = this.isZone ? `󰙟 ${this.windowAlias}` : this.windowAlias;
    meow(`Update window title to: ${alias}`, `meowUiHost][${this.windowId}][updateWindowTitle`, meowLevel.WARN);
    this.windowObj?.setWindowTitle(alias)
      .catch((e: BusinessError) => {
        meow(`Failed to set window title: ${e.message}`, `meowUiHost][${this.windowId}][updateWindowTitle`, meowLevel.ERROR);
      });
  }

  /**
   * Toggle the pin state of the window.
   */
  async togglePin() {
    if (this.windowObj) {
      await this.windowObj.setWindowTopmost(!this.pin)
        .then(() => {
          this.pin = !this.pin;
        })
        .catch((e: BusinessError) => {
          meow(`Failed to set window topmost: ${e.message}`, `meowUiHost][${this.windowId}`, meowLevel.ERROR);
        });
    }
  }

  /**
   * Sets the display orientation of the window.
   */
  async setOrientation(orientation: window.Orientation) {
    return this.windowObj?.setPreferredOrientation(orientation)
      .then((data) => {
        meow(`this.windowObj?.setPreferredOrientation(orientation) Set ${orientation}, Returned: ${JSON.stringify(data)}`, `meowUiHost][${this.windowId}][setOrientation`);
        this.orientation = orientation;
        return true;
      })
      .catch((err: string) => {
        meow(`this.windowObj?.setPreferredOrientation(orientation) Failed: ${JSON.stringify(err)}`, `meowUiHost][${this.windowId}][setOrientation`, meowLevel.ERROR);
        return false;
      });
  }

  /**
   * Sets the alias of the window.
   */
  async setWindowAlias(newAlias: string) {
    newAlias = makeFilenameLegal(newAlias, ''); // Double insurance!
    this.windowAlias = newAlias;
    await this.updateWindowTitle();

    // Zones names
    if (this.isZone) {
      // Replace the last part of current workingDir to the newAlias
      const oldDir = this.workingDir;
      this.workingDir = this.workingDir.replace(/\/[^/]+$/, `/${newAlias}`);
      await renameFolder(oldDir, this.workingDir);
    }
  }

  /**
   * Toggle the windowed fullscreen status of the window.
   */
  async fullscreenWindowed() {
    this.showMore = false;

    // Exit if is already in windowed fullscreen.
    if (this.fullscreenStatus === meowUiFullscreenStatus.FULLSCREEN_WINDOWED) {
      this.fullscreenExit();
      return;
    }

    // For NONE & FULLSCREEN_FULL, enter windowed fullscreen.
    animateToImmediately(defaultAnimation(), () => {
      this.fullscreenStatus = meowUiFullscreenStatus.FULLSCREEN_WINDOWED;
    });
    this.windowObj?.recover().catch((e: BusinessError) => {
      meow(`Failed to recover window: ${e.message}`, `meowUiHost][${this.windowId}][fullscreenWindowed`, meowLevel.ERROR);
    });
    this.windowObj?.setSpecificSystemBarEnabled('status', true).catch((e: BusinessError) => {
      meow(`Failed to show status: ${e.message}`, `meowUiHost][${this.windowId}][fullscreenWindowed`, meowLevel.ERROR);
    });
  }

  /**
   * Toggle the full fullscreen status of the window.
   */
  async fullscreenFull() {
    this.showMore = false;

    // Exit if is already in full fullscreen.
    if (this.fullscreenStatus === meowUiFullscreenStatus.FULLSCREEN_FULL) {
      this.fullscreenExit();
      return;
    }

    // For NONE & FULLSCREEN_WINDOWED, enter full fullscreen.
    animateToImmediately(defaultAnimation(), () => {
      this.fullscreenStatus = meowUiFullscreenStatus.FULLSCREEN_FULL;
    });
    this.windowObj?.maximize().catch((e: BusinessError) => {
      meow(`Failed to maximize window: ${e.message}`, `meowUiHost][${this.windowId}][fullscreenFull`, meowLevel.ERROR);
    });
    this.windowObj?.setSpecificSystemBarEnabled('status', false).catch((e: BusinessError) => {
      meow(`Failed to hide status: ${e.message}`, `meowUiHost][${this.windowId}][fullscreenFull`, meowLevel.ERROR);
    });
    this.windowObj?.setSpecificSystemBarEnabled('navigationIndicator', false).catch((e: BusinessError) => {
      meow(`Failed to hide navigationIndicator: ${e.message}`, `meowUiHost][${this.windowId}][fullscreenFull`, meowLevel.ERROR);
    });
  }

  /**
   * Exit fullscreen.
   */
  fullscreenExit() {
    this.webFullscreenHandler?.exitFullScreen();
    this.windowObj?.recover().catch((e: BusinessError) => {
      meow(`Failed to recover window: ${e.message}`, `meowUiHost][${this.windowId}][fullscreenExit`, meowLevel.ERROR);
    });
    this.windowObj?.setSpecificSystemBarEnabled('status', true).catch((e: BusinessError) => {
      meow(`Failed to show status: ${e.message}`, `meowUiHost][${this.windowId}][fullscreenExit`, meowLevel.ERROR);
    });
    if (this.windowObj) updateNavigationIndicator(this.windowObj); // Even though this.windowObj MUST exist at this moment... We choose the safe way ovo.
    animateToImmediately(defaultAnimation(), () => {
      this.fullscreenStatus = meowUiFullscreenStatus.NONE;
    });
  }

  /**
   * Updates the background color for the window.
   */
  updateWindowBackgroundColor() {
    let color = getColor(meowThemeColorType.SECONDARY) as ResourceColor as string;
    if (useEffects()) {
      if (getCreateMyApp().dark) {
        color = '#ff000000'; // Set all black
      } else {
        color = '#ffffffff'; // Set all white
      }
    }
    try {
      this.windowObj?.setWindowBackgroundColor(color);
      meow(`windowObj.setWindowBackgroundColor("${color}") Success!`, 'meowUiHost][updateWindowBackgroundColor', meowLevel.INFO);
    } catch (e) {
      meow(`windowObj.setWindowBackgroundColor("${color}") Failed: ${e}`, 'meowUiHost][updateWindowBackgroundColor', meowLevel.ERROR);
    }
  }

  /**
   * Hide the address bar overlay for a period.
   */
  requestHideAddressBarOverlay() {
    if (this.showAddressBarOverlay) {
      animateToImmediately(defaultAnimation(), () => {
        this.showAddressBarOverlay = false;
      });
    }
    clearTimeout(this.addressBarOverlayReShowTimeoutId);
    this.addressBarOverlayReShowTimeoutId = setTimeout(() => {
      if (this.addressBarFocused) {
        return; // Reject if user is typing something
      }
      animateToImmediately(defaultAnimation(), () => {
        this.showAddressBarOverlay = true;
      });
    }, 4399);
  }

  /**
   * Show the address bar overlay back.
   */
  requestShowAddressBarOverlay() {
    clearTimeout(this.addressBarOverlayReShowTimeoutId);
    if (!this.showAddressBarOverlay) {
      animateToImmediately(defaultAnimation(), () => {
        this.showAddressBarOverlay = true;
      });
    }
  }

  // FOCUS

  /**
   * Focus address bar.
   * @param uiContext The uiContext.
   */
  requestAddressBarFocus(uiContext: UIContext) {
    this.requestHideAddressBarOverlay();
    try {
      uiContext.getFocusController().requestFocus(addressBarId);
      this.reportAddressBarFocus();
      return true;
    } catch (e) {
      meow(`Failed to request focus: ${e.message}`, `meowUiHost][${this.windowId}][focusAddressbar`, meowLevel.ERROR);
      return false;
    }
  }

  /**
   * Clear address bar focus.
   * @param uiContext The uiContext.
   */
  requestAddressBarBlur(uiContext: UIContext) {
    uiContext.getFocusController().clearFocus();
    this.reportAddressBarBlur();
  }

  /**
   * Called after focusing the adress bar, to synchronize the statuses in this meowUiHost.
   */
  reportAddressBarFocus() {
    clearTimeout(this.addressBarBlurTimeoutId);
    if (!this.addressBarFocused) {
      animateToImmediately(defaultAnimation(), () => {
        this.addressBarFocused = true;
      });
    }
  }

  /**
   * Called after blurring the address bar, to synchronize the statuses in this meowUiHost.
   */
  reportAddressBarBlur() {
    clearTimeout(this.addressBarBlurTimeoutId);
    if (this.addressBarFocused) {
      this.addressBarBlurTimeoutId = setTimeout(() => {
        animateToImmediately(defaultAnimation(), () => {
          this.addressBarFocused = false;
        });
      }, 50);
    }
    this.requestHideAddressBarOverlay();
  }

  // SEARCH / ADDRESS BAR

  /**
   * Sets the address bar content of the window.
   * Also refreshes the keyword entries and / or destination on demand (passed in args).
   * @param newContent The new search content.
   * @param doKeywordRefresh Whether to refresh the keyword entries.
   */
  setAddressBarContent(newContent: string, doKeywordRefresh: boolean, doDestinationRefresh: boolean) {
    this.addressBarContentMajor = newContent;
    if (doKeywordRefresh) {
      this.refreshKeywordEntries();
    }
    if (doDestinationRefresh) {
      this.refreshDestination();
    }
  }

  /**
   * Sets the current field content of the address bar.
   * @param newContent The new field content.
   */
  setCurrentFieldContent(newContent: string, timeout: number = 60) {
    if (this.addressBarContentCurrentField != newContent) {
      this.addressBarContentCurrentField = newContent;
      // Refresh suggestions
      clearTimeout(this.suggestionsRefreshTimeoutId);
      this.suggestionsRefreshTimeoutId = setTimeout(() => {
        this.refreshSuggestions();
      }, timeout);
    }
  }

  /**
   * Tries to auto shift the address bar, if there are query keys available.
   */
  tryAutoShift() {
    if (this.addressBarStatus == AddressBarStatuses.NO_SHIFT) {
      return;
    }
    if (this.searchKeywordEntries.length > 0 && preferedKeysSet.has(this.searchKeywordEntries[0][0])) {
      // Shift to search keyword entries.
      if (this.addressBarStatus == AddressBarStatuses.CAN_SHIFT) {
        animateToImmediately(defaultAnimation(), () => {
          this.addressBarStatus = AddressBarStatuses.SHIFTED;
        });
      }
    } else {
      // Shift back to pure url.
      if (this.addressBarStatus == AddressBarStatuses.SHIFTED) {
        animateToImmediately(defaultAnimation(), () => {
          this.addressBarStatus = AddressBarStatuses.NO_SHIFT;
        });
      }
    }
  }

  /**
   * Refreshes the keyword entries (the queries in the url).
   * @author awa_Liny and enhanced by DeepSeek V4 APi @ Jul 25 2026.s
   */
  refreshKeywordEntries() {
    const entries = getKeywordEntries(this.addressBarContentMajor);

    if (entries.length > 0) {
      entries.sort((a, b) => {
        const aIsPreferred = preferedKeysSet.has(a[0]) ? 0 : 1;
        const bIsPreferred = preferedKeysSet.has(b[0]) ? 0 : 1;
        return aIsPreferred - bIsPreferred;
      });
      this.searchKeywordEntries = entries;

      if (this.addressBarStatus === AddressBarStatuses.NO_SHIFT) {
        this.addressBarStatus = AddressBarStatuses.CAN_SHIFT;
      }
    } else {
      this.searchKeywordEntries = [];
      this.addressBarStatus = AddressBarStatuses.NO_SHIFT;
    }
  }

  /**
   * Refreshes the unified destination.
   */
  refreshDestination() {
    this.searchUnifyResult = unifyDestination(this.addressBarContentMajor, this.addressBarPreferHttps);
  }

  /**
   * Refreshes the suggestions.
   */
  refreshSuggestions() {
    // Generation ID
    this.suggestionsRefreshId += 1; // Iterate this ID.
    const myGeneration = this.suggestionsRefreshId;

    // User-set Limits
    const maxResultsBookmarks = maxSuggestionsBookmark();
    const maxResultsHistorian = maxSuggestionsHistory();

    // Tokenize
    const queryTokens = tokenize(this.addressBarContentCurrentField);

    // History
    if (queryTokens.size > 0 && maxResultsHistorian > 0) {
      const myHistorian = AppStorageV2.connect(meowHistorian)!;
      myHistorian.lookUpHistoryEntries(queryTokens, maxResultsHistorian, false, 0.8, true)
        .then((resultsHistories) => {
          if (myGeneration !== this.suggestionsRefreshId) {
            return; // Not the latest request, drop.
          }
          animateToImmediately(defaultAnimation(), () => {
            this.suggestionsHistories = resultsHistories;
          });
        });
    } else {
      animateToImmediately(defaultAnimation(), () => {
        this.suggestionsHistories = [];
      });
    }

    // Bookmarks
    let newSuggestionsBookmarks: meowBookmarkItem[];
    const myBookmarks = AppStorageV2.connect(meowBookmarkStash)!;
    if (queryTokens.size > 0 && maxResultsBookmarks > 0) {
      const resultsBookmarks = myBookmarks.lookUpBookmarksEntries(queryTokens, maxResultsBookmarks, 0.8);
      newSuggestionsBookmarks = resultsBookmarks;
    } else {
      newSuggestionsBookmarks = [];
    }
    animateToImmediately(defaultAnimation(), () => {
      this.suggestionsBookmarks = newSuggestionsBookmarks;
    });
  }

  /**
   * The universal gateway to submit search on CURRENT TAB!
   * @param url If set, then load the URL. If not, then loads the searchUnifyResult.url
   */
  submitSearchOrLoad(url?: string) {
    if (url) {
      this.addressBarContentMajor = url;
      this.refreshKeywordEntries();
      this.refreshDestination();
    }
    // SEARCH / LOAD!
    const target = this.searchUnifyResult?.url || concatSearchWithEngine('').result;
    this.myTabs.loadOnCurrentTab(target).then(() => {
      meow(`Visit / load [${target}]!`, 'meowUiHost][submitSearchOrLoad', meowLevel.WARN);
    });
  }

  /**
   * Open a NEW TAB with the given URL.
   * @param url The URL.
   */
  openNewTab(url: string) {
    this.myTabs.newTabWrapped(url);
  }

  /**
   * Open a URL in the current tab or a new tab depending on the current tab's state.
   * If the current tab is empty, then the url is loaded on current tab.
   * If there are already contents in this tab, then the url is loaded in a new tab.
   * @param url The URL.
   */
  openUrlAuto(url: string) {
    if (this.myTabs.currentTab?.url) {
      // Current tab is not empty.
      this.openNewTab(url);
    } else {
      // Current tab is empty / no tab is current.
      this.submitSearchOrLoad(url);
    }
  }
}

/**
 * Would there be more?? Hmm...
 */
export enum meowUiGoBackSource {
  BACK,
  ESC
}

export enum meowUiFullscreenStatus {
  NONE,
  FULLSCREEN_WINDOWED,
  FULLSCREEN_FULL
}

/**
 * Clears drag-only UI state in every window. A completed drop or a source-side
 * drag end is global: no window should keep its hover / side-area block.
 * Safe to call from components that don't hold a meowUiHost reference.
 * @param reason Log reason.
 * @param exceptWindowId Window to skip, for callers that clear that window
 *        themselves with a more specific final state.
 */
export function endDragUiInAllWindows(reason: string, exceptWindowId?: string) {
  for (const wId of getCreateMyApp().windowIds) {
    if (wId === exceptWindowId) {
      continue;
    }
    const thatUi = AppStorageV2.connect(meowUiHost, `meowUiHost_${wId}`);
    if (thatUi) {
      thatUi.clearDragUi(reason);
    }
  }
}

/**
 * Clears hover/bookmark hover in every window while preserving side-area drag
 * blocks. Used by targets that may be nested inside the side area.
 */
export function clearDragHoverInAllWindows(reason: string) {
  for (const wId of getCreateMyApp().windowIds) {
    const thatUi = AppStorageV2.connect(meowUiHost, `meowUiHost_${wId}`);
    if (thatUi) {
      thatUi.clearDragHover(reason);
    }
  }
}

/**
* All window orientation enums.
* @returns The GRAND list orz.
* */
export const ALL_WINDOW_ORIENTATIONS = [
  window.Orientation.UNSPECIFIED,
  window.Orientation.PORTRAIT,
  window.Orientation.LANDSCAPE,
  window.Orientation.PORTRAIT_INVERTED,
  window.Orientation.LANDSCAPE_INVERTED,
  window.Orientation.AUTO_ROTATION,
  window.Orientation.AUTO_ROTATION_PORTRAIT,
  window.Orientation.AUTO_ROTATION_LANDSCAPE,
  window.Orientation.AUTO_ROTATION_RESTRICTED,
  window.Orientation.AUTO_ROTATION_PORTRAIT_RESTRICTED,
  window.Orientation.AUTO_ROTATION_LANDSCAPE_RESTRICTED,
  window.Orientation.LOCKED,
  window.Orientation.AUTO_ROTATION_UNSPECIFIED,
  window.Orientation.USER_ROTATION_PORTRAIT,
  window.Orientation.USER_ROTATION_LANDSCAPE,
  window.Orientation.USER_ROTATION_PORTRAIT_INVERTED,
  window.Orientation.USER_ROTATION_LANDSCAPE_INVERTED,
  window.Orientation.FOLLOW_DESKTOP
];

const preferedKeys: string[] = ['q', 'query', 's', 'key', 'wd', 'w', 'word', 'searchKeyWord', 'search_text', 'keyword', 'val', 'value', 'text', 'tag', 'tags', 'search'];
const preferedKeysSet = new Set(preferedKeys);
