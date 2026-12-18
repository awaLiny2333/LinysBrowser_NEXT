import { meow, meowLevel } from "../../../../catstypicalframework/utils/catsLogger";
import { domainOf } from "../../../../catstypicalframework/utils/url";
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
    if (d.trim().toUpperCase() == domain.toUpperCase()) {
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
  const target = domain.trim();
  if (!target) {
    return false;
  }
  const mySettings: meowManagedSettings = getMySettings();
  const list: [string, string][] = mySettings.settingsData[89].value as [string, string][];

  for (let i = 0; i < list.length; i++) {
    const d = list[i][0];
    const s = list[i][1];
    if (d.trim().toUpperCase() == target.toUpperCase()) {
      list[i][1] = s.substring(0, permissionType) + permissionNewValue + s.substring(permissionType + 1);
      mySettings.requestSaveToDisk();
      return true;
    }
  }

  return false;
}

/**
 * Persists a web permission policy of the given origin into settings.
 * Creates the domain record first if it does not exist yet.
 * @param origin The origin of the web page.
 * @param permissionType The type of permission.
 * @param permissionNewValue The value of new permission settings.
 * @returns True if succeeded, false if origin / domain is invalid or modification failed.
 */
export function persistDomainWebPermission(origin: string | undefined, permissionType: WebPermissionEntry, permissionNewValue: WebPermissionOption) {
  if (!origin) {
    meow(`Cannot persist web permission: no origin.`, 'permissions][persistDomainWebPermission', meowLevel.WARN);
    return false;
  }
  const domain = domainOf(origin);
  if (!domain) {
    meow(`Cannot persist web permission: empty domain for origin [${origin}].`, 'permissions][persistDomainWebPermission', meowLevel.WARN);
    return false;
  }
  ensureExistWebPermissions(domain);
  if (!modifyWebPermission(domain, permissionType, permissionNewValue)) {
    meow(`modifyWebPermission failed for domain [${domain}], permission type [${permissionType}].`, 'permissions][persistDomainWebPermission', meowLevel.WARN);
    return false;
  }
  return true;
}