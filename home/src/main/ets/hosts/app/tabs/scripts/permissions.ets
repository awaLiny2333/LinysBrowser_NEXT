import { meow, meowLevel } from "../../../../catstypicalframework/utils/catsLogger";
import { findAllIndices } from "../../../../catstypicalframework/utils/strings";
import { belongsToDomain, domainOf } from "../../../../catstypicalframework/utils/url";
import { WebPermissionEntry, WebPermissionOption, webPermissionEntryTypeCount, webPermissionProtectedResources } from "../../../../components/constants";
import { getMySettings } from "../../../../components/settings";
import { meowManagedSettings } from "../../../userdata/settings/classes/meowManagedSettings";

/**
 * Snapshot of Extra Policies (SSL, geolocation, screen capture).
 * These are not Protected Resources.
 */
export interface WebExtraPoliciesSnapshot {
  sslPolicy: WebPermissionOption;
  geolocationPolicy: WebPermissionOption;
  screenCapturePolicy: WebPermissionOption;
}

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
 * @param domainProposed Optional domain captured with the dialog request. When provided it is used as-is; an empty string prevents persistence.
 * @returns True if succeeded, false if origin / domain is invalid or modification failed.
 */
export function persistDomainWebPermission(origin: string | undefined, permissionType: WebPermissionEntry, permissionNewValue: WebPermissionOption, domainProposed?: string) {
  if (!origin) {
    meow(`Cannot persist web permission: no origin.`, 'permissions][persistDomainWebPermission', meowLevel.WARN);
    return false;
  }
  // An explicitly empty domain means the request origin could not be resolved.
  // Do not fall back to a domain derived later and bind the rule to another site.
  const domain = (domainProposed === undefined ? domainOf(origin) : domainProposed).trim();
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

/**
 * Builds the URL used to look up web permission settings.
 */
function webPermissionSettingsUrl(origin: string, requestDomain: string): string {
  return origin || (requestDomain ? `https://${requestDomain}` : '');
}

/**
 * Reads the protected-resource rules for a URL into the supplied allowed and
 * auto-deny lists. Protected resources are MIDI, video, audio, and sensors.
 */
export function readWebProtectedResourcesSettings(url: string | undefined, allowed: string[], autoDeny: string[]) {
  // Read site rules
  for (const sitePermissionOption of getMySettings().settingsData[89].value as [string, string][]) {
    if (belongsToDomain(url || '', sitePermissionOption[0])) {
      // Auto permits
      const permits = findAllIndices(sitePermissionOption[1], WebPermissionOption.AUTO_PERMIT);
      for (const entry of permits) {
        if (webPermissionProtectedResources.has(entry)) {
          const prt = webPermissionProtectedResources.get(entry);
          if (prt && !allowed.includes(prt)) {
            allowed.push(prt);
          }
        }
      }
      // Auto denies
      const denies = findAllIndices(sitePermissionOption[1], WebPermissionOption.AUTO_DENY);
      for (const entry of denies) {
        if (webPermissionProtectedResources.has(entry)) {
          const prt = webPermissionProtectedResources.get(entry);
          if (prt && !autoDeny.includes(prt)) {
            autoDeny.push(prt);
          }
        }
      }
    }
  }
}

/**
 * Reads the Extra Policies for a URL: SSL, geolocation, and screen capture.
 * These three are Extra Policies, not Protected Resources.
 */
export function readWebExtraPoliciesSettings(url: string | undefined): WebExtraPoliciesSnapshot {
  const extraPolicies: WebExtraPoliciesSnapshot = {
    sslPolicy: WebPermissionOption.ASK_EACH_TIME,
    geolocationPolicy: WebPermissionOption.ASK_EACH_TIME,
    screenCapturePolicy: WebPermissionOption.ASK_EACH_TIME,
  };
  // Read site rules
  for (const sitePermissionOption of getMySettings().settingsData[89].value as [string, string][]) {
    if (belongsToDomain(url || '', sitePermissionOption[0])) {
      // Auto permits
      const permits = findAllIndices(sitePermissionOption[1], WebPermissionOption.AUTO_PERMIT);
      for (const entry of permits) {
        if (entry == WebPermissionEntry.SSL_ERROR) {
          extraPolicies.sslPolicy = WebPermissionOption.AUTO_PERMIT;
        } else if (entry == WebPermissionEntry.GEOLOCATION) {
          extraPolicies.geolocationPolicy = WebPermissionOption.AUTO_PERMIT;
        } else if (entry == WebPermissionEntry.SCREEN_CAPTURE) {
          extraPolicies.screenCapturePolicy = WebPermissionOption.AUTO_PERMIT;
        }
      }
      // Auto denies
      const denies = findAllIndices(sitePermissionOption[1], WebPermissionOption.AUTO_DENY);
      for (const entry of denies) {
        if (entry == WebPermissionEntry.SSL_ERROR) {
          extraPolicies.sslPolicy = WebPermissionOption.AUTO_DENY;
        } else if (entry == WebPermissionEntry.GEOLOCATION) {
          extraPolicies.geolocationPolicy = WebPermissionOption.AUTO_DENY;
        } else if (entry == WebPermissionEntry.SCREEN_CAPTURE) {
          extraPolicies.screenCapturePolicy = WebPermissionOption.AUTO_DENY;
        }
      }
    }
  }
  return extraPolicies;
}

/**
 * Returns the protected resources allowed for the given request origin.
 * The current page's in-memory session allows are used when the origin
 * belongs to the current page domain; otherwise only persisted site rules
 * for the origin are read.
 */
export function getAllowedProtectedResourcesFor(origin: string, domain: string, currentDomain: string, currentAllowed: string[]): string[] {
  const requestDomain = domain || domainOf(origin);
  // An empty request domain cannot match the current page, even when the tab's
  // current domain is also empty.
  if (requestDomain && requestDomain == (currentDomain || '')) {
    return currentAllowed;
  }
  const allowed: string[] = [];
  const autoDeny: string[] = [];
  readWebProtectedResourcesSettings(webPermissionSettingsUrl(origin, requestDomain), allowed, autoDeny);
  return allowed;
}

/**
 * Returns the Extra Policies (SSL, geolocation, and screen capture) for a
 * request origin. The current page's in-memory policies are used when the
 * origin belongs to the current page domain; otherwise persisted rules are
 * read.
 */
export function getWebExtraPoliciesFor(
  origin: string,
  domain: string,
  currentDomain: string,
  currentSslPolicy: WebPermissionOption,
  currentGeolocationPolicy: WebPermissionOption,
  currentScreenCapturePolicy: WebPermissionOption,
): WebExtraPoliciesSnapshot {
  const requestDomain = domain || domainOf(origin);
  // An empty request domain cannot match the current page, even when the tab's
  // current domain is also empty.
  if (requestDomain && requestDomain == (currentDomain || '')) {
    return {
      sslPolicy: currentSslPolicy,
      geolocationPolicy: currentGeolocationPolicy,
      screenCapturePolicy: currentScreenCapturePolicy,
    };
  }
  return readWebExtraPoliciesSettings(webPermissionSettingsUrl(origin, requestDomain));
}

/**
 * Splits an OnPermissionRequestEvent's protected resources into already-allowed,
 * auto-denied, and still-undecided lists for the request's origin/domain.
 * The current page's in-memory session lists are used when the request
 * belongs to the current page; otherwise persisted rules for the request's
 * origin are read. Called when a protected-resource request arrives, before a
 * card is queued for the remaining resources.
 */
export function classifyProtectedResources(
  event: OnPermissionRequestEvent,
  allowed: string[],
  denied: string[],
  remaining: string[],
  origin: string,
  domain: string,
  currentDomain: string,
  currentAllowed: string[],
  currentAutoDeny: string[],
) {
  const requestDomain = domain || domainOf(origin);
  const usesCurrentPage = requestDomain != '' && requestDomain == (currentDomain || '');
  let allowedForRequest = currentAllowed;
  let autoDenyForRequest = currentAutoDeny;
  if (!usesCurrentPage) {
    allowedForRequest = [];
    autoDenyForRequest = [];
    readWebProtectedResourcesSettings(webPermissionSettingsUrl(origin, requestDomain), allowedForRequest, autoDenyForRequest);
  }
  for (const resource of event.request.getAccessibleResource()) {
    if (allowedForRequest.includes(resource)) {
      allowed.push(resource);
    } else if (autoDenyForRequest.includes(resource)) {
      denied.push(resource);
    } else {
      remaining.push(resource);
    }
  }
}

/**
 * Adds or removes one protected resource in the tab's in-memory allowed and
 * auto-deny lists so the two lists never contain the same resource.
 */
export function rememberProtectedResource(allowedList: string[], autoDenyList: string[], resource: string, allowed: boolean) {
  const targetList = allowed ? allowedList : autoDenyList;
  const oppositeList = allowed ? autoDenyList : allowedList;
  if (!targetList.includes(resource)) {
    targetList.push(resource);
  }
  let oppositeIndex = oppositeList.indexOf(resource);
  while (oppositeIndex >= 0) {
    oppositeList.splice(oppositeIndex, 1);
    oppositeIndex = oppositeList.indexOf(resource);
  }
}

/**
 * Calls the ArkWeb permission callback with an empty allowed list. Used for
 * cancellation and as a fallback when normal completion cannot answer the
 * callback.
 */
export function denyProtectedResourceRequest(event: OnPermissionRequestEvent, allowed: string[], denied: string[]) {
  try {
    event.request.grant([]);
    meow(`Denied protected resources (cancel or fallback). Allowed: [${allowed}], denied: [${denied}]`, 'permissions][denyProtectedResourceRequest', meowLevel.WARN);
  } catch (e) {
    meow(`Failed to deny protected resources: ${e}`, 'permissions][denyProtectedResourceRequest', meowLevel.ERROR);
  }
}
