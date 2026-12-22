import { unifiedDataChannel } from '@kit.ArkData';
import { UIContext } from '@kit.ArkUI';
import lazy { meow, meowLevel } from '../../../../catstypicalframework/utils/catsLogger';
import { defaultAnimation } from '../../../../components/settings';
import lazy { meowTabInfoUnifiedType } from '../../tabs/classes/meowTabsBunch';
import { meowDragArea, meowUiHost } from '../../../system/windows/classes/meowUiHost';
import lazy { getCreateMyApp } from '../../../system/windows/scripts/helpers';
import lazy { getMyBoard } from './helpers';

/**
 * Whether the drop contains a dragged tab from this app. Both the app-wide tab
 * tunnel and the tab record type are checked so a stale tunnel cannot make an
 * ordinary scratchboard drop look like a tab drag.
 */
function isDraggedTab(records: unifiedDataChannel.UnifiedRecord[], tag: string): boolean {
  if (getCreateMyApp().dataTunnelForTabs === undefined) {
    return false;
  }
  for (const record of records) {
    try {
      if (record.getTypes().join('.') === meowTabInfoUnifiedType) {
        return true;
      }
    } catch (e) {
      meow(`Failed to inspect drag record types: ${e}`, tag, meowLevel.WARN);
    }
  }
  return false;
}

/**
 * Reads the records of a drop event and puts every accepted record into the
 * scratching board. Shared by the root/side drop areas and the address bar,
 * which hides itself during a drag and behaves as a scratchboard drop target.
 * A dragged tab is adopted like a tab bar drop instead of being added to the
 * scratching board.
 *
 * @param event The drop event.
 * @param uiContext Used to resolve the temporary directory for images.
 * @param myUi The window that received the drop; its sidebar switches to the
 *             scratching board when that panel is configured.
 * @param area The drag area that received the drop (root, side area, address bar).
 * @param tag Log tag for diagnostics.
 * @param markSuccess Whether to report DRAG_SUCCESSFUL; used by the address bar.
 */
export function dropEventToScratchingBoard(
  event: DragEvent,
  uiContext: UIContext,
  myUi: meowUiHost,
  area: meowDragArea,
  tag: string = 'dropEventToScratchingBoard',
  markSuccess: boolean = false
) {
  // Clear the drag UI first; the business handling below may throw.
  myUi.dragAreaDrop(area);
  meow(`Into Scratching Board! 快到碗裡來！`, tag, meowLevel.WARN);

  let records: unifiedDataChannel.UnifiedRecord[] = [];
  try {
    records = event.getData().getRecords();
    meow(`Received ${records.length} records from drag event.`, tag);
  } catch (e) {
    meow(`Failed to get records from drag event: ${e}`, tag, meowLevel.ERROR);
  }

  if (isDraggedTab(records, tag)) {
    meow(`Dragged tab detected; adopting it like a tab bar drop.`, tag, meowLevel.WARN);
    try {
      const adopted = myUi.myTabs.receiveTabFromMyAppTunnel();
      event.setResult(adopted ? DragResult.DRAG_SUCCESSFUL : DragResult.DRAG_FAILED);
    } catch (e) {
      meow(`Failed to adopt dragged tab: ${e}`, tag, meowLevel.ERROR);
      event.setResult(DragResult.DRAG_FAILED);
    }
    return;
  }
  if (records.length > 0 && getCreateMyApp().dataTunnelForTabs !== undefined) {
    // The payload is readable and clearly not a tab; drop a stale tunnel so it
    // cannot affect the next drag's prompts or tab-bar drop.
    getCreateMyApp().dataTunnelForTabs = undefined;
    meow(`Cleared stale tab tunnel after a non-tab drop.`, tag, meowLevel.WARN);
  }

  const tempDir = `${uiContext.getHostContext()!.tempDir}/scratching-board`;
  const myBoard = getMyBoard();
  animateToImmediately(defaultAnimation(), () => {
    myBoard.addEntries(records, tempDir);
  });
  // Every scratchboard drop (root, side area, address bar) uses this helper,
  // so switching the sidebar here keeps all entry points consistent.
  myUi.showScratchingBoardIfConfigured();
  if (markSuccess) {
    event.setResult(DragResult.DRAG_SUCCESSFUL);
  }
}
