import { WebPermissionOption, webPermissionEntryTypeCount, WebPermissionEntry } from "../../../../components/constants";
import { getMySettings } from "../../../../components/settings";
import { meowManagedSettings } from "../../../userdata/settings/classes/meowManagedSettings";

/**
 * Creates a new domain record item into the settings of web permissions.
 * @param domainProposed The domain proposed.
 */
export function ensureExistWebPermissions(domainProposed: string) {
  const domain = domainProposed.trim();
  if (!domain) {
    // No content.
    return;
  }

  const mySettings: meowManagedSettings = getMySettings();
  const list: [string, string][] = mySettings.settingsData[89].value as [string, string][];

  for (let i = 0; i < list.length; i++) {
    const d = list[i][0];
    if (d.toUpperCase() == domain.toUpperCase()) {
      // Already exist.
      return;
    }
  }

  list.push([domain, WebPermissionOption.ASK_EACH_TIME.repeat(webPermissionEntryTypeCount)]);
  mySettings.requestSaveToDisk();
}

/**
 * Modifies the settings of a specific permission of a specific domain.
 * @param domain The domain.
 * @param permissionType The type of permission.
 * @param permissionNewValue The value of new permission settings.
 * @returns True if succeeded, false if domain not found or other failure.
 */
export function modifyWebPermission(domain: string, permissionType: WebPermissionEntry, permissionNewValue: WebPermissionOption) {
  const mySettings: meowManagedSettings = getMySettings();
  const list: [string, string][] = mySettings.settingsData[89].value as [string, string][];

  for (let i = 0; i < list.length; i++) {
    const d = list[i][0];
    const s = list[i][1];
    if (d.toUpperCase() == domain.toUpperCase()) {
      list[i][1] = s.substring(0, permissionType) + permissionNewValue + s.substring(permissionType + 1);
      mySettings.requestSaveToDisk();
      return true;
    }
  }

  return false;
}