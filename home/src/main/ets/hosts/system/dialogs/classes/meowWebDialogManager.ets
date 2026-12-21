import { common } from "@kit.AbilityKit";
import lazy { meow, meowLevel } from "../../../../catstypicalframework/utils/catsLogger";
import lazy { defaultAnimation } from "../../../../components/settings";
import lazy { domainOf } from "../../../../catstypicalframework/utils/url";
import lazy { denyProtectedResourceRequest, getAllowedProtectedResourcesFor } from "../../../app/tabs/scripts/permissions";
import { meowTabInfo } from "../../../app/tabs/classes/meowTabInfo";
import { openDialogRequestType } from "./meowDialogManager";

// Request ids are process-wide so a request can move between window queues safely.
let nextWebDialogId: number = 0;

/**
 * A dialog request from the web area whose ArkWeb callback has not been called yet.
 *
 * Unlike a global openDialogRequest, a web request is kept in a queue instead
 * of the single lastRequest field. The request also stores input state that
 * must survive tab switches, card remounts, and window moves.
 */
@ObservedV2
export class meowWebDialogRequest {
  id: string;
  target: openDialogRequestType;
  param: string | number | boolean | object;
  tab: meowTabInfo | undefined;
  // Origin of the page or frame that opened this dialog. Used for display and
  // for matching and persisting Web Permissions settings.
  origin: string = '';
  // Domain of the origin above. Kept separately so Web Permissions state,
  // session updates, and persistence stay bound to the page that opened the dialog.
  domain: string = '';
  // Set when a card or the manager starts handling this request, so the ArkWeb
  // callback is not called a second time. An asynchronous call may not have
  // finished yet.
  resolved: boolean = false;
  // Set by the manager when it cancels a request. Asynchronous protected-resource
  // and geolocation code checks this before calling the ArkWeb callback of a
  // page that may already be gone.
  cancelled: boolean = false;
  @Trace appeared: boolean = false; // Card fade-in state; kept on the request across tab switches and window moves.
  // Prompt
  @Trace promptValue: string = '';
  promptInitialized: boolean = false;
  // HTTP Auth
  @Trace username: string = '';
  @Trace password: string = '';
  // Protected resources
  @Trace remainingProtectedResources: string[] = [];
  @Trace allowedProtectedResources: string[] = [];
  @Trace deniedProtectedResources: string[] = [];

  constructor(
    id: string,
    target: openDialogRequestType,
    param: string | number | boolean | object,
    tab: meowTabInfo | undefined,
    origin: string = '',
    domain: string = '',
  ) {
    this.id = id;
    this.target = target;
    this.param = param;
    this.tab = tab;
    this.origin = origin;
    this.domain = domain;
  }

  /**
   * Removes the request from the queue of the window that currently contains
   * the tab. While a protected-resource or geolocation request is still being handled,
   * the tab and its myUi may already refer to another window.
   */
  removeFromQueue() {
    this.tab?.myUi.myWebDialog.remove(this.id);
  }

  /**
   * Asks the queue of the window that currently contains the tab to close this
   * request after a user X/Cancel action.
   */
  dismissFromUser() {
    this.tab?.myUi.myWebDialog.dismissFromUser(this.id);
  }
}

/**
 * Per-window queue of dialogs shown over the web area.
 *
 * These requests do not use meowDialogManager, because that manager keeps
 * only one window-level CustomDialog request at a time. This separate queue
 * lets the web area show several cards at once without blocking the title bar
 * and side area.
 */
@ObservedV2
export class meowWebDialogManager {
  @Trace requests: meowWebDialogRequest[] = [];

  /**
   * Queue a new web dialog. Newest requests are put on top of the list.
   * `origin` is the requesting page or frame origin; `domain` is its domain.
   * The domain falls back to the origin only. A request whose origin is opaque
   * or unparsable keeps an empty domain instead of claiming the tab's domain.
   */
  requestOpen(target: openDialogRequestType, param: string | number | boolean | object, tab: meowTabInfo | undefined, origin: string = '', domain: string = '') {
    const requestDomain = domain || domainOf(origin);
    const req = new meowWebDialogRequest(`meowWebDialog_${nextWebDialogId++}`, target, param, tab, origin, requestDomain);
    animateToImmediately(defaultAnimation(), () => {
      this.requests.unshift(req);
    });
    meow(`Web dialog queued: [${target}] (${this.requests.length} waiting)`, 'meowWebDialogManager', meowLevel.INFO);
    return req;
  }

  /**
   * Reads the requests that are visible in the current tab's web area.
   */
  requestsForTab(tab: meowTabInfo | undefined) {
    return this.requests.filter((req) => req.tab == tab);
  }

  /**
   * Removes a request from this window's queue. This method does not call any
   * ArkWeb callback.
   */
  remove(id: string) {
    const index = this.requests.findIndex((req) => req.id == id);
    if (index > -1) {
      animateToImmediately(defaultAnimation(), () => {
        this.requests.splice(index, 1);
      });
    }
  }

  /**
   * Handles Back/Esc for the tab. Returns true if the tab has a request. If the
   * first request is already being handled (for example, it is waiting for a
   * system permission), this method returns true without closing another card,
   * so the Back/Esc event is not passed to the rest of the browser.
   */
  closeTopForTab(tab: meowTabInfo | undefined) {
    for (const req of this.requests) {
      if (req.tab == tab) {
        // The first card is already being handled (for example, it is waiting
        // for a system permission). Return true without closing the next card,
        // so this Back/Esc event stops here.
        if (req.resolved) {
          return true;
        }
        this.dismissFromUser(req.id);
        return true;
      }
    }
    return false;
  }

  /**
   * Closes a request when the user presses X, Cancel, Back, or Esc.
   * Protected-resource requests keep resources already allowed and reclassify
   * any remaining ones. Requests closed by cancelForTab or cancelAll (tab
   * sleep, tab close, or window close) deny all resources.
   */
  dismissFromUser(id: string) {
    const req = this.requests.find((r) => r.id == id);
    if (!req || req.resolved) {
      return;
    }
    if (req.target == openDialogRequestType.PROTECTED_RESOURCES) {
      const event = (req.param as [OnPermissionRequestEvent, meowTabInfo])[0];
      const tab = req.tab;
      req.resolved = true;
      if (!tab) {
        denyProtectedResourceRequest(event, req.allowedProtectedResources, req.deniedProtectedResources);
        this.remove(req.id);
        return;
      }
      try {
        const origin = req.origin || event.request.getOrigin();
        // Remaining resources may already be allowed for this request's domain
        // (for example by another permission card). Keep those allowed; deny the rest.
        const allowedForRequest = getAllowedProtectedResourcesFor(origin, req.domain, tab.domain || '', tab.allowedProtectedResources);
        for (const resource of req.remainingProtectedResources) {
          if (allowedForRequest.includes(resource)) {
            req.allowedProtectedResources.push(resource);
          } else {
            req.deniedProtectedResources.push(resource);
          }
        }
        req.remainingProtectedResources = [];
        const context = tab.myUi.myTabs.uiContext.getHostContext() as common.UIAbilityContext | undefined;
        tab.completeProtectedResourceRequest(event, req.allowedProtectedResources, req.deniedProtectedResources, context, () => req.cancelled, req.domain)
          .catch((e: Error) => {
            meow(`Failed to finish protected resource request after the user closed the card: ${e}`, 'meowWebDialogManager][dismissFromUser', meowLevel.ERROR);
            if (!req.cancelled) {
              denyProtectedResourceRequest(event, req.allowedProtectedResources, req.deniedProtectedResources);
            }
          })
          .finally(() => {
            req.removeFromQueue();
          });
      } catch (e) {
        meow(`Failed to finish protected resource request after the user closed the card: ${e}`, 'meowWebDialogManager][dismissFromUser', meowLevel.ERROR);
        denyProtectedResourceRequest(event, req.allowedProtectedResources, req.deniedProtectedResources);
        req.removeFromQueue();
      }
      return;
    }
    this.cancel(req);
  }

  /**
   * Moves requests with their tab to another window's queue.
   * The tab keeps the same ArkWeb event handlers; only the UI host changes.
   */
  transferForTab(tab: meowTabInfo, target: meowWebDialogManager) {
    if (target == this) {
      return;
    }
    const moving = this.requests.filter((req) => req.tab == tab);
    if (moving.length == 0) {
      return;
    }
    animateToImmediately(defaultAnimation(), () => {
      this.requests = this.requests.filter((req) => req.tab != tab);
      target.requests = [...moving, ...target.requests];
    });
    meow(`Web dialogs transferred: [${tab.url}] (${moving.length} requests)`, 'meowWebDialogManager][transferForTab', meowLevel.INFO);
  }

  /**
   * Cancels all requests of a tab that is sleeping or closing. Requests that
   * already started handling are removed without another ArkWeb callback.
   */
  cancelForTab(tab: meowTabInfo | undefined) {
    for (const req of [...this.requests]) {
      if (req.tab == tab) {
        this.cancel(req);
      }
    }
  }

  /**
   * Cancels all remaining web requests when the window closes. Requests that
   * already started handling are removed without another ArkWeb callback.
   */
  cancelAll() {
    for (const req of [...this.requests]) {
      this.cancel(req);
    }
  }

  /**
   * Cancels one request. Calls the type-specific cancel callback only when the
   * request has not started handling; an already handled request is removed
   * without another callback. The request is removed from the queue in both
   * cases.
   */
  private cancel(req: meowWebDialogRequest) {
    req.cancelled = true;
    if (!req.resolved) {
      req.resolved = true;
      try {
        switch (req.target) {
          case openDialogRequestType.ALERT:
            (req.param as OnAlertEvent).result.handleCancel();
            break;
          case openDialogRequestType.CONFIRM:
            (req.param as OnConfirmEvent).result.handleCancel();
            break;
          case openDialogRequestType.PROMPT:
            (req.param as OnPromptEvent).result.handleCancel();
            break;
          case openDialogRequestType.SSL_ERROR:
            (req.param as SslErrorEvent).handler.handleCancel();
            break;
          case openDialogRequestType.PROTECTED_RESOURCES:
            denyProtectedResourceRequest((req.param as [OnPermissionRequestEvent, meowTabInfo])[0], req.allowedProtectedResources, req.deniedProtectedResources);
            break;
          case openDialogRequestType.SCREEN_CAPTURE:
            (req.param as [OnScreenCaptureRequestEvent, meowTabInfo])[0].handler.deny();
            break;
          case openDialogRequestType.WEB_GEOLOCATION: {
            const event = (req.param as [OnGeolocationShowEvent, meowTabInfo])[0];
            event.geolocation.invoke(event.origin, false, false);
            break;
          }
          case openDialogRequestType.HTTP_AUTH:
            (req.param as OnHttpAuthRequestEvent).handler.cancel();
            break;
          default:
            break;
        }
      } catch (e) {
        meow(`Failed to cancel web dialog [${req.target}]: ${e}`, 'meowWebDialogManager][cancel', meowLevel.ERROR);
      }
    }
    this.remove(req.id);
  }
}
