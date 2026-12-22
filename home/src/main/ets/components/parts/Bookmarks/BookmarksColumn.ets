import { unifiedDataChannel } from '@kit.ArkData';
import { meow, meowLevel } from '../../../catstypicalframework/utils/catsLogger';
import { defaultInnerRadius } from '../../../catstypicalframework/utils/ui';
import { openDialogRequestType } from '../../../hosts/system/dialogs/classes/meowDialogManager';
import { requestDialog } from '../../../hosts/system/dialogs/scripts/dialog';
import { meowAppHost } from '../../../hosts/system/windows/classes/meowAppHost';
import { endDragUiInAllWindows, meowDragArea, meowUiHost } from '../../../hosts/system/windows/classes/meowUiHost';
import { getCreateMyApp } from '../../../hosts/system/windows/scripts/helpers';
import { globalMessage, meowAppMessageType } from '../../../hosts/system/windows/scripts/messaging';
import { meowBookmarkItem } from '../../../hosts/userdata/bookmarks/classes/meowBookmarkItem';
import { nowHtmlTimestamp } from '../../../hosts/userdata/bookmarks/scripts/helpers';
import { meowBookmarkItemUnifiedType } from '../../../hosts/userdata/bookmarks/scripts/drop';
import { MooStringItem } from '../../common/MooStringItem';
import { MooSymbolButton } from '../../common/MooSymbolButton';
import { MooTextModifier } from '../../common/MooTextModifier';
import { meowThemeColorType, mooTextType, standardSpacing } from '../../constants';
import { defaultAnimation, getColor, isPreferRightHand, useEffects } from '../../settings';

@ComponentV2
struct BookmarksColumn {
  // Config
  @Param @Once selectMode: boolean = false; // False for normal (display and edit) mode, true for select mode.
  @Param @Once inSidebar: boolean = false; // True when shown inside the sidebar panel; affects drag-area semantics.
  // Hosts
  @Param @Require myUi: meowUiHost;
  @Local myApp: meowAppHost = getCreateMyApp(); // For event receiving.
  // Params
  @Param @Require folder: meowBookmarkItem;
  @Param @Require canCloseThis: boolean;
  @Param @Require selectedItem: meowBookmarkItem;
  @Param @Require columnWidth: number;
  @Param @Require avoidBar: boolean;
  // UI
  @Local inDragMode: boolean = true; // By default true, to allow dragging instead of rearranging. TODO: find an elegant way to have them coexist.
  @Local inMore: boolean = false; // By default false, to allow showing more options.
  @Local refreshFlag: boolean = false;
  @Local expandedItems: Set<meowBookmarkItem> = new Set();
  listScroller: Scroller = new Scroller();
  // Requests
  @Event requestSaveAndBroadcastSync: () => void; // Request the MeowBookmarksPanel to save changes to disk, and request an app-wide broadcast of refresh to sync bookmarks statuses.
  @Event requestImport: () => void;
  @Event requestExport: () => void;
  // Events (Panel)
  @Event requestSubLevelOpen: (item: meowBookmarkItem) => void; // Open a sub folder
  @Event requestSubLevelClose: () => void; // Close the opening sub folder
  @Event requestCardClose: () => void; // This card is closed
  @Event requestVisit: (url: string) => void;
  @Event onSelect: (item: meowBookmarkItem) => void; // Called when this column folder is selected. For select mode only.
  // Drag drop: the panel owns the viewport-wide drop target and routes drops by pointer position.
  @Event registerColumn: (folder: meowBookmarkItem, scrollBottom: () => void) => void;
  @Event unregisterColumn: (folder: meowBookmarkItem) => void;
  @Event onFieldDrop: () => void; // A drop landed on one of this column's edit inputs.

  build() {
    Column({ space: standardSpacing }) {
      Stack({ alignContent: Alignment.Bottom }) {
        this.BookmarksList();
        if (this.somethingDraggingAboveMe) {
          Text($r('app.string.Bookmarks_drop')).attributeModifier(new MooTextModifier(mooTextType.TITLE))
            .width('100%').height('100%').padding(standardSpacing)
            .hitTestBehavior(HitTestMode.Transparent).textAlign(TextAlign.Center);
        }
      }
      .backgroundColor(useEffects() ? getColor(meowThemeColorType.PRIMARY) : getColor(meowThemeColorType.SECONDARY))
      .border({ width: useEffects() ? 1 : 0, color: $r('sys.color.icon_fourth'), radius: defaultInnerRadius })
      // .alignItems(VerticalAlign.Bottom)
      .layoutWeight(1);

      this.BottomControl();
    }
    .width(this.columnWidth)
    .animation(defaultAnimation());
  }

  getFolderChildren() {
    this.refreshFlag; // To refresh!
    return Array.from(this.folder.children);
  }

  /**
   * The drag area this column reports to meowUiHost. Columns inside the sidebar
   * keep the side area blocked/expanded; dialog columns are plain bookmark columns.
   */
  get dragArea() {
    return this.inSidebar ? meowDragArea.BOOKMARK_COLUMN_IN_SIDE : meowDragArea.BOOKMARK_COLUMN_IN_DIALOG;
  }

  /**
   * Whether a drag is hovering this column. Centralized in meowUiHost so every
   * drag-end path (drop / drag end / cancel / window close / watchdog) can clear it.
   */
  get somethingDraggingAboveMe() {
    return this.myUi.bookmarkDragHover === this.folder;
  }

  aboutToAppear(): void {
    // Register the scroll-to-bottom callback for this folder. Drop handling is
    // owned by the panel and addressed directly by folder, so it never uses a
    // stale column callback.
    this.registerColumn(this.folder, (): void => {
      this.listScroller.scrollEdge(Edge.Bottom);
    });
  }

  aboutToDisappear(): void {
    this.unregisterColumn(this.folder);
    // A column can be removed while it is the current drag target (e.g. a
    // bookmark refresh closes the open folder). The host checks folder identity.
    this.myUi.dragAreaLeave(this.dragArea, this.folder);
  }

  @Monitor('folder')
  refreshFolder() {
    this.refreshFlag = !this.refreshFlag;
    // A column reused for another folder must not carry the previous folder's
    // transient UI state into it.
    this.inMore = false;
    this.inDragMode = true;
    this.expandedItems.clear();
    // Repeat may reuse a column node for a new folder without re-running
    // aboutToAppear; keep the scroll callback registered for the new folder.
    this.registerColumn(this.folder, (): void => {
      this.listScroller.scrollEdge(Edge.Bottom);
    });
  }

  @Monitor('myApp.crossAppMessageTunnel')
  receiveMessage() {
    if (this.myApp.crossAppMessageTunnel == undefined) {
      return;
    }
    const msg = this.myApp.crossAppMessageTunnel;
    if (msg.type == meowAppMessageType.BOOKMARKS_REFRESH) {
      this.refreshFlag = !this.refreshFlag;
      try {
        if (this.folder.children.indexOf(this.selectedItem) < 0) {
          this.requestSubLevelClose();
        }
      } catch (e) {
        // This won't really happen actually.
      }
    }
  }

  @Builder
  BookmarksList() {
    List({ space: standardSpacing * 0.75, scroller: this.listScroller }) {
      Repeat(this.getFolderChildren())
        .each((item: RepeatItem<meowBookmarkItem>) => {
          ListItem() {
            MooStringItem({
              allowEdit: !this.selectMode,
              clickable: true,
              maxLines: undefined, // Unlimited lines!
              enableLinkField: !item.item.isFolder,
              icon: item.item.isFolder ? '󰃅  ' : '',
              item: this.getLabelLinkItem(item.item),
              index: item.index,
              isSelected: this.selectedItem == item.item,
              onFieldDrop: () => {
                this.onFieldDrop();
              },
              onFieldDragEnter: () => {
                if (this.inSidebar) {
                  this.myUi.dragAreaEnter(meowDragArea.PLAIN_SIDEAREA_INSIDE);
                }
              },
              onFieldDragLeave: () => {
                if (this.inSidebar) {
                  this.myUi.dragAreaLeave(meowDragArea.PLAIN_SIDEAREA_INSIDE);
                }
              },
              clickAction: () => {
                // If is dragging a folder, and the user tries to open the folder that is exactly being dragged, we reject this opening!
                if (this.myApp.dataTunnelForBookmarks?.item == item.item) {
                  meow('Trying to open the folder dragged?? No way!', 'BookmarksColumn][onSelect', meowLevel.WARN);
                  return;
                }
                if (this.selectedItem == item.item) {
                  this.requestSubLevelClose(); // Close this folder
                  return;
                }
                if (item.item.isFolder) {
                  this.requestSubLevelOpen(item.item); // Folder: Should open this folder.
                } else if (!this.selectMode) {
                  this.requestVisit(item.item.url); // Bookmark: Should visit the web site
                }
              },
              onEdited: (newValues) => {
                item.item.title = newValues[0];
                item.item.url = newValues[1];
                item.item.searchKey = `${item.item.url.toLowerCase()}|${item.item.title.toLowerCase()}`;
                item.item.date_modified = nowHtmlTimestamp();
                // meow(`heard this.onEdit(${index}, [${newValues[0]}, ${newValues[1]}])`, 'BookmarksColumn][onEdit', meowLevel.WARN);
                this.requestSaveAndBroadcastSync();
              },
              onDelete: () => {
                try {
                  this.folder.children.splice(item.index, 1);
                  this.requestSaveAndBroadcastSync();
                } catch (e) {
                  meow(`Error deleting bookmark: ${e}`, 'BookmarksColumn][onDelete', meowLevel.ERROR);
                }
                this.expandedItems.delete(item.item);
              },
              onEditExpand: () => {
                this.expandedItems.add(item.item);
              },
              onEditShrink: () => {
                this.expandedItems.delete(item.item);
              }
            })
              .opacity((this.selectMode && !item.item.isFolder) || (this.myApp.dataTunnelForBookmarks?.item == item.item) ? 0.5 : 1) // This might be potentially a performance throttle, but it works for now... :P
              .draggable(this.inDragMode && !this.selectMode && !this.expandedItems.has(item.item) ? true : undefined)
              .onDragStart((event: DragEvent) => {
                if (this.selectedItem == item.item) {
                  this.requestSubLevelClose();
                }
                // This would call all bookmark panels across all windows to close the folder
                // and therefore ensure that the folder dragged is not an "opened" folder:
                globalMessage(meowAppMessageType.BOOKMARKS_DRAGGED, item.item);
                // Drag.
                if (this.inSidebar) {
                  this.myUi.startDragFromSideArea();
                }
                this.sendDrag(event, item.item);
              })
              .onDragEnd(() => {
                this.endDrag();
              });
          };
        })
        .onMove(!this.inDragMode && !this.selectMode ? (from: number, to: number) => {
          try {
            const item = this.folder.children.splice(from, 1);
            this.folder.children.splice(to, 0, item[0]);
            this.requestSaveAndBroadcastSync();
          } catch (e) {
            meow(`Error moving item: ${e}`, 'BookmarksColumn][onMove', meowLevel.ERROR);
          }
        } : undefined)
        .virtualScroll();
    }
    .opacity(this.somethingDraggingAboveMe ? 0.5 : 1)
    .alignListItem(isPreferRightHand() ? ListItemAlign.End : ListItemAlign.Start)
    .width('100%')
    .height('auto')
    .padding(standardSpacing * 0.75);
  }

  @Builder
  BottomControl() {
    Row({ space: standardSpacing * 0.5 }) {
      // More and text title
      if (this.inMore) {
        Blank().layoutWeight(1);

        // Import bookmarks.
        MooSymbolButton({
          icon: $r('sys.symbol.cube_and_arrow_down'),
          clickAction: () => {
            this.requestImport();
          }
        });

        // Export folder.
        MooSymbolButton({
          icon: $r('sys.symbol.save'),
          clickAction: () => {
            this.requestExport();
          }
        });

        // Toggle drag mode
        MooSymbolButton({
          icon: this.inDragMode ? $r('sys.symbol.move') : $r('sys.symbol.swap'),
          onHold: true,
          clickAction: () => {
            this.inDragMode = !this.inDragMode;
          }
        });

        // Add folder.
        MooSymbolButton({
          icon: $r('sys.symbol.folder_badge_plus'),
          clickAction: () => {
            // New folder
            const label = `New Folder on ${new Date().toLocaleString()}`;
            const newFolder = new meowBookmarkItem(true, label, '');
            animateToImmediately(defaultAnimation(), () => {
              try {
                this.folder.children.push(newFolder);
                this.requestSaveAndBroadcastSync();
              } catch (e) {
                meow(`Error adding folder: ${e}`, 'BookmarksColumn][onAddFolder', meowLevel.ERROR);
              }
            });
            this.listScroller.scrollEdge(Edge.Bottom);
          }
        });

        // Add bookmark.
        MooSymbolButton({
          icon: $r('sys.symbol.book_closed_right_left_badge_plus'),
          clickAction: () => {
            // New bookmark
            const autoLabel = `New Bookmark on ${new Date().toLocaleString()}`;
            const canFetch = this.myUi.myTabs.currentTab?.url;
            const label = canFetch ? this.myUi.myTabs.currentTab?.title || autoLabel : autoLabel;
            const link = canFetch ? this.myUi.myTabs.currentTab?.url || '' : '';
            const newBookmark = new meowBookmarkItem(false, label, link);
            animateToImmediately(defaultAnimation(), () => {
              try {
                this.folder.children.push(newBookmark);
                this.requestSaveAndBroadcastSync();
              } catch (e) {
                meow(`Error adding bookmark: ${e}`, 'BookmarksColumn][onAddBookmark', meowLevel.ERROR);
              }
            });
            this.listScroller.scrollEdge(Edge.Bottom);
          }
        });

        // Open in bookmarks dialog
        MooSymbolButton({
          icon: $r('sys.symbol.arrow_right_up_and_square'),
          isEnabled: this.myUi.myDialog.isEmpty(),
          clickAction: () => {
            requestDialog(this.myUi.myDialog, openDialogRequestType.BOOKMARKS, undefined, false);
          }
        });
      } else {
        Text(this.folder.title).attributeModifier(new MooTextModifier()).wordBreak(WordBreak.BREAK_ALL).maxLines(2).padding({ left: standardSpacing * 0.5, right: standardSpacing * 0.5 }).layoutWeight(1);
      }

      if (this.selectMode) {
        // OK
        MooSymbolButton({
          icon: $r('sys.symbol.checkmark'),
          clickAction: () => {
            this.onSelect(this.folder);
          }
        });
      } else {
        // Toggle More mode
        MooSymbolButton({
          icon: $r('sys.symbol.dot_grid_2x2'),
          onHold: this.inMore,
          clickAction: () => {
            animateToImmediately(defaultAnimation(), () => {
              this.inMore = !this.inMore;
            });
          }
        });
      }

      // Close card.
      if (this.canCloseThis) {
        MooSymbolButton({
          icon: $r('sys.symbol.xmark'),
          clickAction: () => {
            this.requestCardClose();
          }
        });
      }
    }
    .padding({ bottom: this.avoidBar ? standardSpacing * 1.25 : 0 }) // Avoid scroller
    .direction(isPreferRightHand() ? Direction.Ltr : Direction.Rtl);
  }

  /**
   * Get label and link of an item.
   * @param item The item.
   * @returns [label, link]
   */
  getLabelLinkItem(item: meowBookmarkItem) {
    this.refreshFlag;
    return [item.title, item.url];
  }

  /**
   * Send drag event.
   * @param event The event to process and be sent.
   * @param item The meowBookmarkItem to be sent in the event.
   */
  sendDrag(event: DragEvent, item: meowBookmarkItem) {
    // Put the item (to be sent) in meowAppHost.

    getCreateMyApp().dataTunnelForBookmarks = { item: item, parent: this.folder };

    // Fill data :P
    let unifiedData = new unifiedDataChannel.UnifiedData();

    if (!item.isFolder) {
      // URL record
      let hyperlinkRecord: unifiedDataChannel.Hyperlink = new unifiedDataChannel.Hyperlink();
      hyperlinkRecord.url = item.url;
      hyperlinkRecord.description = item.title;
      unifiedData.addRecord(hyperlinkRecord);
      // Text in MD
      let textRecord: unifiedDataChannel.PlainText = new unifiedDataChannel.PlainText();
      textRecord.textContent = `[${item.title}](${item.url})`;
      unifiedData.addRecord(textRecord);
    }

    // Application defined bookmark item record
    let bookmarkItemRecord = new unifiedDataChannel.ApplicationDefinedRecord();
    bookmarkItemRecord.applicationDefinedType = meowBookmarkItemUnifiedType;
    unifiedData.addRecord(bookmarkItemRecord);

    // Set!
    event.setData(unifiedData);
  }

  /**
   * Called on the end of drag. Clears drag UI in every window and this.myApp.dataTunnelForBookmarks tunnel.
   */
  endDrag() {
    meow(`onDragEnd! Clear this.myApp.dataTunnelForBookmarks!`, 'BookmarksColumn][onDragEnd', meowLevel.WARN);
    console.log(' ');
    endDragUiInAllWindows('bookmark-drag-end');
    this.myApp.dataTunnelForBookmarks = undefined; // Clear!
  }
}

export { BookmarksColumn };
