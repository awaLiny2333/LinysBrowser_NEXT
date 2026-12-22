import { uniformTypeDescriptor, unifiedDataChannel } from '@kit.ArkData';
import lazy { meow, meowLevel } from '../../../../catstypicalframework/utils/catsLogger';
import lazy { meowBookmarkItem } from '../classes/meowBookmarkItem';
import lazy { getCreateMyApp } from '../../../system/windows/scripts/helpers';

/**
 * The Unified Type name of bookmark items.
 * This is used to verify the dropped items inside a bookmark folder.
 */
export const meowBookmarkItemUnifiedType = 'ApplicationDefined.meowBookmarkItem.flag';

/**
 * Handles a unified drop on a bookmark folder: moves a dragged bookmark/folder
 * from the app tunnel, or adds usable hyperlinks.
 *
 * The target folder is passed explicitly so the caller does not need to hold a
 * reference to a particular column component (reused/removed columns must not
 * receive drops for a folder they no longer display).
 *
 * @param folder The target bookmark folder.
 * @param records The unified records from the drop event.
 * @param onChanged Called when the folder contents changed and should be saved/broadcast.
 * @returns True if the drop was accepted, false if it failed.
 */
export function receiveBookmarkDrop(folder: meowBookmarkItem, records: unifiedDataChannel.UnifiedRecord[], onChanged: () => void): boolean {
  meow(`onDrop: [${records.length}]`, `BookmarksDrop][${folder.title}`, meowLevel.WARN);

  // GOAL: verify that this is a drop of meowBookmarkItemUnifiedType.
  // So as long as we find one meowBookmarkItemUnifiedType, this drop is from bookmark folder to bookmark folder.
  // If not, we just pick the addable ones (hyperlinks)
  let legalMeowBookmarkItemUnifiedType = false;
  const usableBookmarks: meowBookmarkItem[] = [];
  for (let i = 0; i < records.length; i++) {
    // Ignore unknown type.
    const type = records[i].getTypes().join('.');
    if (type == meowBookmarkItemUnifiedType) {
      legalMeowBookmarkItemUnifiedType = true;
      meow(`[${i}] Record type: ${type}. Meowy meowBookmarkItemUnifiedType!`, `BookmarksDrop][${folder.title}`);
    } else if (type == uniformTypeDescriptor.UniformDataType.HYPERLINK) {
      meow(`[${i}] Record type: ${type}. Meowy hyperlink!`, `BookmarksDrop][${folder.title}`);
      const thisRecord = records[i] as unifiedDataChannel.Hyperlink;
      usableBookmarks.push(new meowBookmarkItem(false, thisRecord.description || 'Meow', thisRecord.url));
    } else {
      meow(`[${i}] Rejected. Unknown record type: ${type}. Accepts only [${meowBookmarkItemUnifiedType}] or [${uniformTypeDescriptor.UniformDataType.HYPERLINK}]!`, `BookmarksDrop][${folder.title}`, meowLevel.ERROR);
    }
  }

  // ILLEGAL: PUSH USABLE BOOKMARKS (GAINDED FROM HYPERLINKS)

  if (!legalMeowBookmarkItemUnifiedType) {
    // Push the usable links to the folder.
    try {
      if (usableBookmarks.length > 0) {
        folder.children.push(...usableBookmarks);
        onChanged();
      } else {
        meow(`No usable bookmarks discovered. No actions taken.`, `BookmarksDrop][${folder.title}`, meowLevel.WARN);
      }
    } catch (e) {
      meow(`Error adding bookmarks: ${e}`, `BookmarksDrop][${folder.title}`, meowLevel.ERROR);
    }
    return true;
  }

  // NOW THIS IS A LEGAL DROP FROM FOLDER TO FOLDER!

  // Grab info from AppStatuses
  const pack = getCreateMyApp().dataTunnelForBookmarks;
  if (pack == undefined) {
    meow(`getMyApp().dataTunnelForBookmarks is undefined. Rejected!`, `BookmarksDrop][${folder.title}`, meowLevel.ERROR);
    return false;
  }

  // Data operations.
  try {
    const sourceIndex = pack.parent.children.indexOf(pack.item);
    if (sourceIndex === -1) {
      meow(`Dragged item [${pack.item.title}] is no longer in its source folder. Rejected.`, `BookmarksDrop][${folder.title}`, meowLevel.WARN);
      return false;
    }
    folder.children.push(pack.item); // Push into new folder.
    pack.parent.children.splice(sourceIndex, 1); // Remove original! — Delete the item.
  } catch (e) {
    meow(`Error adding item: ${e}`, `BookmarksDrop][${folder.title}`, meowLevel.ERROR);
    return false;
  }
  onChanged(); // Save bookmarks

  return true;
}
