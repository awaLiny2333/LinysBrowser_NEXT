import { unifiedDataChannel } from '@kit.ArkData';
import { UIContext } from '@kit.ArkUI';
import lazy { meow, meowLevel } from '../../../../catstypicalframework/utils/catsLogger';
import { defaultAnimation } from '../../../../components/settings';
import { meowDragArea, meowUiHost } from '../../../system/windows/classes/meowUiHost';
import lazy { getMyBoard } from './helpers';

/**
 * Reads the records of a drop event and puts every accepted record into the
 * scratching board. Shared by the root/side drop areas and the address bar,
 * which hides itself during a drag and behaves as a scratchboard drop target.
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
