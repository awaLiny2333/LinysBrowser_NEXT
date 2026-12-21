import lazy { meow, meowLevel } from "../../../../catstypicalframework/utils/catsLogger";
import lazy { defaultAnimation } from "../../../../components/settings";
import { meowTabInfo } from "../../../app/tabs/classes/meowTabInfo";
import { openDialogRequestType } from "./meowDialogManager";

// Request ids are process-wide so a request can move between window queues safely.
let nextWebDialogId: number = 0;

/**
 * A pending dialog request from the web area.
 *
 * Unlike the global openDialogRequest, web requests are queued instead of
 * being kept in a single lastRequest slot. The request also owns the small
 * amount of input state that has to survive a list item being recycled.
 */
@ObservedV2
export class meowWebDialogRequest {
  id: string;
  target: openDialogRequestType;
  param: string | number | boolean | object;
  tab: meowTabInfo | undefined;
  resolved: boolean = false;
  @Trace appeared: boolean = false; // Card fade-in state; survives list recycling and window transfer.
  // Prompt
  @Trace promptValue: string = '';
  promptInitialized: boolean = false;
  // HTTP Auth
  @Trace username: string = '';
  @Trace password: string = '';
  // Permissions
  @Trace remainingPermissions: string[] = [];
  @Trace allowedPermissions: string[] = [];
  @Trace deniedPermissions: string[] = [];
  permissionsInitialized: boolean = false;

  constructor(id: string, target: openDialogRequestType, param: string | number | boolean | object, tab: meowTabInfo | undefined) {
    this.id = id;
    this.target = target;
    this.param = param;
    this.tab = tab;
  }
}

/**
 * Per-window queue of dialogs that belong in front of the web area.
 *
 * These requests deliberately do not go through meowDialogManager: that
 * manager is a single-slot, window-level CustomDialog system. Keeping the web
 * queue separate lets the web area show many cards at once without blocking
 * the browser chrome.
 */
@ObservedV2
export class meowWebDialogManager {
  @Trace requests: meowWebDialogRequest[] = [];

  /**
   * Queue a new web dialog. Newest requests are put on top of the list.
   */
  requestOpen(target: openDialogRequestType, param: string | number | boolean | object, tab: meowTabInfo | undefined) {
    const req = new meowWebDialogRequest(`meowWebDialog_${nextWebDialogId++}`, target, param, tab);
    animateToImmediately(defaultAnimation(), () => {
      this.requests.unshift(req);
    });
    meow(`Web dialog queued: [${target}] (${this.requests.length} pending)`, 'meowWebDialogManager', meowLevel.INFO);
    return req;
  }

  /**
   * Reads the requests that are visible in the current tab's web area.
   */
  requestsForTab(tab: meowTabInfo | undefined) {
    return this.requests.filter((req) => req.tab == tab);
  }

  /**
   * Removes a request that has already been answered by its card.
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
   * Answers the top visible web request with a cancel/deny. Returns whether
   * one was actually pending.
   */
  closeTopForTab(tab: meowTabInfo | undefined) {
    for (const req of this.requests) {
      if (req.tab == tab && !req.resolved) {
        this.cancel(req);
        return true;
      }
    }
    return false;
  }

  /**
   * Moves pending requests with their tab to another window's queue.
   * The tab keeps its live ArkWeb event handlers; only the UI host changes.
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
    meow(`Web dialogs transferred: [${tab.url}] (${moving.length} pending)`, 'meowWebDialogManager][transferForTab', meowLevel.INFO);
  }

  /**
   * Answers all requests that belong to a tab that is closing or sleeping.
   */
  cancelForTab(tab: meowTabInfo | undefined) {
    for (const req of [...this.requests]) {
      if (req.tab == tab) {
        this.cancel(req);
      }
    }
  }

  /**
   * Answers every remaining web request, e.g. when the window closes.
   */
  cancelAll() {
    for (const req of [...this.requests]) {
      this.cancel(req);
    }
  }

  /**
   * Cancels one request. The web callback is answered exactly once, then the
   * request disappears from the queue.
   */
  private cancel(req: meowWebDialogRequest) {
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
          case openDialogRequestType.WEB_PERMISSIONS:
            (req.param as [OnPermissionRequestEvent, meowTabInfo])[0].request.grant([]);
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
