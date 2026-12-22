import { AppStorageV2 } from '@kit.ArkUI';
import { unifiedDataChannel } from '@kit.ArkData';
import { meow, meowLevel } from '../../../catstypicalframework/utils/catsLogger';
import { meowDragArea, meowUiHost } from '../../../hosts/system/windows/classes/meowUiHost';
import { globalMessage, meowAppMessageType } from '../../../hosts/system/windows/scripts/messaging';
import { meowBookmarkItem } from '../../../hosts/userdata/bookmarks/classes/meowBookmarkItem';
import { meowBookmarkStash } from '../../../hosts/userdata/bookmarks/classes/meowBookmarkStash';
import { receiveBookmarkDrop } from '../../../hosts/userdata/bookmarks/scripts/drop';
import { minimumCardWidth, standardSpacing } from '../../constants';
import { defaultAnimation, isPreferRightHand, sideareaShouldBeOnTheRight, useEffects } from '../../settings';
import { BookmarksColumn } from './BookmarksColumn';

let nextBookmarksPanelId = 0;
let nextBookmarkFolderKey = 0;

/**
 * Be the most convenient bookmark manager in the industry!!! :O
 */
@ComponentV2
struct MeowBookmarksPanel {
  // Config
  @Param @Once needPadding: boolean = true;
  @Param @Once selectMode: boolean = false; // False for normal (display and edit) mode, true for select mode.
  @Param @Once inSidebar: boolean = false; // Passed through to columns for drag-area semantics.
  // Hosts
  @Param @Require myUi: meowUiHost;
  @Local myBookmarks: meowBookmarkStash = AppStorageV2.connect(meowBookmarkStash)!;
  // UI
  @Param @Once panelWidth: number = 0;
  // Drag drop (panel-wide viewport target)
  rowId: string = `meow-bookmarks-row-${nextBookmarksPanelId++}`;
  folderKeys: Map<meowBookmarkItem, string> = new Map();
  columnScrollBottoms: Map<meowBookmarkItem, () => void> = new Map();
  lastTargetLevel: number = -1;
  lastTargetQueryAt: number = 0;
  // Events (Panel)
  @Event requestVisit: (url: string) => void;
  @Event onSelect: (folder: meowBookmarkItem, path: string) => void; // Called when this column folder is selected. For select mode only.

  aboutToAppear(): void {
    // Initialize
    if (this.myUi.openedStack.length == 0) {
      this.refreshRoot();
    }
  }

  @Monitor('myBookmarks.root')
  refreshRoot() {
    this.myUi.openedStack = [this.myBookmarks.root];
    this.myUi.openedIndexOfLevels = [undefined];
    this.pruneDragRegistries();
    meow('REFRESH!', 'MeowBookmarksPanel][refreshRoot', meowLevel.WARN);
  }

  @Monitor('myUi.openedStack')
  onOpenedStackChanged() {
    this.pruneDragRegistries();
  }

  build() {
    Scroll() {
      Row({ space: standardSpacing * 0.75 }) {
        Repeat(this.myUi.openedStack)
          .key((folder: meowBookmarkItem) => this.getFolderKey(folder))
          .each((item: RepeatItem<meowBookmarkItem>) => {
            BookmarksColumn({
              myUi: this.myUi,
              selectMode: this.selectMode,
              inSidebar: this.inSidebar,
              canCloseThis: item.index > 0,
              columnWidth: this.cWidth,
              avoidBar: this.maxC < this.myUi.openedStack.length,
              selectedItem: this.myUi.openedIndexOfLevels[item.index],
              folder: item.item,
              registerColumn: (folder: meowBookmarkItem, scrollBottom: () => void) => {
                this.columnScrollBottoms.set(folder, scrollBottom);
              },
              unregisterColumn: (folder: meowBookmarkItem) => {
                this.columnScrollBottoms.delete(folder);
              },
              onFieldDrop: () => {
                this.myUi.dragAreaDrop(this.dragArea);
              },
              requestSubLevelOpen: (folder) => {
                animateToImmediately(defaultAnimation(), () => {
                  this.closeAllRightOf(item.index); // Pop all levels on the right
                  this.myUi.openedIndexOfLevels[item.index] = folder; // Set opened index in that level.
                  // Push the new level on the right
                  this.myUi.openedStack.push(folder);
                  this.myUi.openedIndexOfLevels.push(undefined);
                });
              },
              requestSubLevelClose: () => {
                this.closeAllRightOf_Animated(item.index); // Pop all levels on the right
              },
              requestCardClose: () => {
                // The base layer folder won't call this. I trust it. :P
                this.closeAllRightOf_Animated(item.index - 1); // Pop all levels on the right
              },
              requestVisit: (url: string) => {
                this.requestVisit(url);
              },
              requestSaveAndBroadcastSync: () => {
                this.myBookmarks.requestSaveToDisk();
                globalMessage(meowAppMessageType.BOOKMARKS_REFRESH);
              },
              requestImport: () => {
                this.myBookmarks.importHTMLfromDocuments(item.item).then(() => {
                  globalMessage(meowAppMessageType.BOOKMARKS_REFRESH);
                });
              },
              requestExport: () => {
                this.myBookmarks.exportHTMLtoDocuments(item.item);
              },
              onSelect: (folder) => {
                // This is only for select mode.
                const position = this.myUi.openedStack.indexOf(folder);
                this.onSelect(folder, `/${this.myUi.openedStack.slice(0, position + 1).join('/')}`);
              }
            });
          });
      }
      .direction(isPreferRightHand() ? Direction.Ltr : Direction.Rtl)
      .justifyContent(isPreferRightHand() ? FlexAlign.End : FlexAlign.Start)
      .alignItems(VerticalAlign.Bottom)
      .padding(this.needPadding ? standardSpacing : 0)
      .id(this.rowId);
    }
    .scrollBar(this.maxC < this.myUi.openedStack.length ? BarState.On : BarState.Off)
    .onAreaChange((oldValue, newValue) => {
      if ((oldValue.width as number != newValue.width as number) && (newValue.width as number != this.panelWidth)) {
        this.panelWidth = newValue.width as number;
      }
    })
    .direction(isPreferRightHand() ? Direction.Rtl : Direction.Ltr)
    .width('100%')
    .edgeEffect(EdgeEffect.Spring)
    .scrollable(ScrollDirection.Horizontal)
    .onDragEnter((event: DragEvent) => {
      this.onPanelDragEnter(event);
    })
    .onDragMove((event: DragEvent) => {
      this.onPanelDragMove(event);
    })
    .onDragLeave(() => {
      this.onPanelDragLeave();
    })
    .onDrop((event: DragEvent) => {
      this.onPanelDrop(event);
    });
  }

  /**
   * The drop area reported to meowUiHost for this panel.
   */
  get dragArea() {
    return this.inSidebar ? meowDragArea.BOOKMARK_COLUMN_IN_SIDE : meowDragArea.BOOKMARK_COLUMN_IN_DIALOG;
  }

  getFolderKey(folder: meowBookmarkItem): string {
    let key = this.folderKeys.get(folder);
    if (key === undefined) {
      this.pruneDragRegistries();
      key = `meow-bookmark-folder-${nextBookmarkFolderKey++}`;
      this.folderKeys.set(folder, key);
    }
    return key;
  }

  /**
   * Drops cached keys and scroll callbacks for folders that are no longer in
   * the open stack. Folders are plain objects with no stable id, so both maps
   * use object identity; pruning keeps them bounded when the stack changes
   * (including external trims from Index on BOOKMARKS_DRAGGED) and lets old
   * bookmark trees be collected.
   */
  private pruneDragRegistries() {
    const current = new Set<meowBookmarkItem>(this.myUi.openedStack);
    for (const folder of Array.from(this.folderKeys.keys())) {
      if (!current.has(folder)) {
        this.folderKeys.delete(folder);
      }
    }
    for (const folder of Array.from(this.columnScrollBottoms.keys())) {
      if (!current.has(folder)) {
        this.columnScrollBottoms.delete(folder);
      }
    }
  }

  /**
   * Resolves which column is under the pointer.
   *
   * The panel's horizontal Scroll is the only drop target; columns have no
   * drop handlers. This avoids the ArkUI drag target lookup finding columns
   * that are clipped by the Scroll (it does not consider clipping), while
   * still letting any visible column receive a drop.
   */
  getDragTargetLevel(event: DragEvent): number {
    const count = this.myUi.openedStack.length;
    if (count <= 0) {
      return -1;
    }
    const width = this.cWidth;
    if (!Number.isFinite(width) || width <= 0) {
      return -1;
    }
    try {
      const ui = this.getUIContext();
      const row = ui.getComponentUtils().getRectangleById(this.rowId);
      if (!row || !(row.size.width > 0)) {
        return -1;
      }
      // getRectangleById reports the layout position; the effects mode shifts
      // the side-area Row by a graphic translate, so compensate the pointer.
      const sideAreaTranslatePx = this.inSidebar && useEffects()
        ? ui.vp2px(sideareaShouldBeOnTheRight() ? standardSpacing : -standardSpacing)
        : 0;
      const pointerPx = ui.vp2px(event.getWindowX()) - sideAreaTranslatePx;
      const rowLeftPx = row.windowOffset.x;
      const paddingPx = ui.vp2px(this.needPadding ? standardSpacing : 0);
      const columnPx = ui.vp2px(width);
      const gapPx = ui.vp2px(standardSpacing * 0.75);
      // The Row normally lays out exactly as wide as its content (cWidth fills
      // the viewport, so this free-space term is 0). If it is ever wider, both
      // justifyContent cases (End for LTR, Start for RTL) leave the free space
      // on the left side of the Row.
      const contentPx = paddingPx * 2 + count * columnPx + (count - 1) * gapPx;
      const contentLeftPx = paddingPx + Math.max(0, row.size.width - contentPx);
      let raw = Math.floor((pointerPx - rowLeftPx - contentLeftPx) / (columnPx + gapPx));
      raw = Math.max(0, Math.min(count - 1, raw));
      return isPreferRightHand() ? raw : count - 1 - raw;
    } catch (e) {
      meow(`Failed to resolve bookmark column: ${e}`, 'MeowBookmarksPanel][getDragTargetLevel', meowLevel.WARN);
      return -1;
    }
  }

  getFolderAtLevel(level: number): meowBookmarkItem | undefined {
    return level >= 0 && level < this.myUi.openedStack.length ? this.myUi.openedStack[level] : undefined;
  }

  /**
   * Falls back to the host's hovered bookmark folder when the pointer/row
   * geometry cannot be resolved (e.g. while the row is being laid out).
   */
  getDropFolder(event: DragEvent): meowBookmarkItem | undefined {
    const level = this.getDragTargetLevel(event);
    const target = this.getFolderAtLevel(level);
    if (target !== undefined) {
      return target;
    }
    const hovered = this.myUi.bookmarkDragHover;
    return hovered !== undefined && this.myUi.openedStack.indexOf(hovered) >= 0 ? hovered : undefined;
  }

  onPanelDragEnter(event: DragEvent) {
    this.lastTargetLevel = this.getDragTargetLevel(event);
    this.lastTargetQueryAt = Date.now();
    this.myUi.dragAreaEnter(this.dragArea, this.getFolderAtLevel(this.lastTargetLevel));
  }

  onPanelDragMove(event: DragEvent) {
    // getRectangleById walks the component tree; while the pointer keeps
    // moving, query the geometry at most about 30 times per second.
    const now = Date.now();
    if (now - this.lastTargetQueryAt >= 32) {
      this.lastTargetLevel = this.getDragTargetLevel(event);
      this.lastTargetQueryAt = now;
    }
    this.myUi.dragAreaMove(this.dragArea, this.getFolderAtLevel(this.lastTargetLevel));
  }

  onPanelDragLeave() {
    this.myUi.dragAreaLeave(this.dragArea);
  }

  onPanelDrop(event: DragEvent) {
    const folder = this.getDropFolder(event);
    // Clear drag UI before any business logic: getData()/receiveBookmarkDrop()
    // must not be able to leave stale drag state behind.
    this.myUi.dragAreaDrop(this.dragArea);

    let records: unifiedDataChannel.UnifiedRecord[] = [];
    try {
      records = event.getData().getRecords();
    } catch (e) {
      meow(`Error handling drag event: ${e}`, 'MeowBookmarksPanel][onPanelDrop', meowLevel.ERROR);
      event.setResult(DragResult.DRAG_FAILED);
      return;
    }

    if (!folder) {
      event.setResult(DragResult.DRAG_FAILED);
      return;
    }

    let result = false;
    try {
      result = receiveBookmarkDrop(folder, records, () => {
        this.myBookmarks.requestSaveToDisk();
        globalMessage(meowAppMessageType.BOOKMARKS_REFRESH);
      });
    } catch (e) {
      meow(`Error processing bookmark drop: ${e}`, `MeowBookmarksPanel][onPanelDrop][${folder.title}`, meowLevel.ERROR);
    }
    if (result) {
      event.setResult(DragResult.DRAG_SUCCESSFUL);
      // Re-resolve the callback after the UI settles: the column may have been
      // removed or replaced in the meantime, and its Scroller would be stale.
      setTimeout(() => {
        if (this.myUi.openedStack.indexOf(folder) < 0) {
          return;
        }
        const scrollBottom = this.columnScrollBottoms.get(folder);
        if (scrollBottom) {
          scrollBottom();
        }
      }, 10);
    } else {
      event.setResult(DragResult.DRAG_FAILED);
    }
  }

  get maxC() {
    const maxColumn = Math.floor(this.panelWidth / (minimumCardWidth * 0.5));
    const columnCount = Math.min(maxColumn, this.myUi.openedStack.length);
    return columnCount;
  }

  get cWidth() {
    const maxColumn = Math.floor(this.panelWidth / (minimumCardWidth * 0.5));
    const columnCount = Math.min(maxColumn, this.myUi.openedStack.length);
    const columnSpaceCount = columnCount - 1;
    const frameSpace = this.needPadding ? 2 * standardSpacing : 0;
    const columnWidth = (this.panelWidth - columnSpaceCount * standardSpacing * 0.75 - frameSpace) / columnCount;
    return columnWidth;
  }

  /**
   * Close all levels on the right of the given index, with animation.
   * The #idx card is safe from this.
   * @param idx The index of the level to close.
   */
  closeAllRightOf_Animated(idx: number) {
    animateToImmediately(defaultAnimation(), () => {
      this.closeAllRightOf(idx);
    });
  }

  /**
   * Close all levels on the right of the given index.
   * The #idx card is safe from this.
   * @param idx The index of the level to close.
   */
  closeAllRightOf(idx: number) {
    this.myUi.openedStack = this.myUi.openedStack.slice(0, idx + 1);
    this.myUi.openedIndexOfLevels = this.myUi.openedIndexOfLevels.slice(0, idx + 1);
    this.myUi.openedIndexOfLevels[idx] = undefined; // Clear opened index in that level.
    this.pruneDragRegistries();
  }
}

export { MeowBookmarksPanel };
