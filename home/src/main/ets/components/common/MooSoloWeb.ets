import lazy { webview } from '@kit.ArkWeb';
import lazy { meow, meowLevel } from '../../catstypicalframework/utils/catsLogger';
import lazy { getMyDawn } from '../../hosts/app/downloads/scripts/helper';
import lazy { disableImages, disableJS, forceDark, viewableSchemes } from '../../hosts/app/tabs/scripts/helpers';
import lazy { intelligentTrackingPrevention, useAdBlock } from '../../hosts/app/tabs/settings';
import lazy { applyUserAgentClientHints } from '../../hosts/app/tabs/scripts/userAgents';
import lazy { openDialogRequestType } from '../../hosts/system/dialogs/classes/meowDialogManager';
import lazy { requestDialog } from '../../hosts/system/dialogs/scripts/dialog';
import lazy { getCreateMyApp } from '../../hosts/system/windows/scripts/helpers';
import { meowAppHost } from '../../hosts/system/windows/classes/meowAppHost';
import { meowAppMessageType } from '../../hosts/system/windows/scripts/messaging';
import { meowDragArea, meowUiHost } from '../../hosts/system/windows/classes/meowUiHost';
import { getMySettings } from '../settings';

/**
 * The standalone web component that can hold some contents.
 * E.g. in the context menu of a main web.
 */
@ComponentV2
export struct MooSoloWeb {
  // Params
  @Param @Require url: string;
  // The main purpose is to auto load the web in the side bar after app start. If this web component is called from a onNewWindow event, the url should be automatically loaded and we don't need to do anything.
  @Param autoLoadUrlOnControllerAttached: boolean = false;
  @Param userAgent: string = '';
  @Local realUrl: string = this.url;
  @Local myApp: meowAppHost = getCreateMyApp();
  // UI
  @Param @Require myUi: meowUiHost;
  @Param inSideArea: boolean = false; // True only for the sidebar's custom Web; controls drag area semantics.
  @Param radius: number = 0;
  // Web
  @Param controllerMeow: webview.WebviewController = new webview.WebviewController();
  // Events
  @Event onDropMe: () => void;
  @Event onUrlUpdate: (url: string) => void;
  @Event onWindowExit: () => void;

  get dragArea() {
    return this.inSideArea ? meowDragArea.PLAIN_SIDEAREA_INSIDE : meowDragArea.PLAIN_SIDEAREA_OUTSIDE;
  }

  build() {
    Web({ src: '', controller: this.controllerMeow })
      .databaseAccess(true)
      .zoomControlAccess(getMySettings().settingsData[87].value as boolean) // Allow / block zoom
      .fileAccess(true)
      .domStorageAccess(true)
      .mixedMode(MixedMode.All)
      .mediaOptions({ audioExclusive: false })
      .darkMode(WebDarkMode.Auto) // Dark mode!
      .forceDarkAccess(forceDark(this.realUrl)) // Force dark mode
      .javaScriptAccess(!disableJS(this.realUrl))
      .imageAccess(!disableImages(this.realUrl))
      .onlineImageAccess(!disableImages(this.realUrl))
      .onLoadIntercept((event) => {
        // Intercept jumps
        let intercept = false;
        const url: string = event.data.getRequestUrl();
        const scheme = url.split(':')[0];
        if (!viewableSchemes.includes(scheme)) {
          intercept = true;
          // Ask for decision from the user to jump or not.
          meow(`Jump to [${url}]?`, 'MooSoloWeb][requestload');
          requestDialog(this.myUi.myDialog, openDialogRequestType.JUMP, [this.url, event.data.getRequestUrl()], true);
        }
        return intercept;
      })
      .onDragEnter(() => {
        this.myUi.dragAreaEnter(this.dragArea);
      })
      .onDrop(() => {
        this.myUi.dragAreaDrop(this.dragArea);
        this.onDropMe();
      })
      .onDragLeave(() => {
        this.myUi.dragAreaLeave(this.dragArea);
      })
      .onProgressChange(() => {
        this.updateUrl();
      })
      .onPageEnd(() => {
        this.updateUrl();
      })
      .onPageBegin(() => {
        this.applyClientHints();
        this.updateUrl();
      })
      .onControllerAttached(() => {
        // Set UserAgent
        if (this.userAgent) {
          try {
            this.controllerMeow.setCustomUserAgent(this.userAgent);
          } catch (e) {
            meow(`this.controllerMeow.setCustomUserAgent(this.userAgent); Failed: ${e}`, 'MooSoloWeb][setUserAgent', meowLevel.ERROR);
          }
        }
        // UA-CH metadata must be registered on every controller; this also covers controllers
        // that rely on the app-level UA (userAgent is empty).
        this.applyClientHints();
        // Ad blocker
        if (useAdBlock()) {
          try {
            this.controllerMeow.enableAdsBlock(true);
          } catch (e) {
            meow(`this.controllerMeow.enableAdsBlock(true); Failed: ${e}`, 'MooSoloWeb][onControllerAttached', meowLevel.ERROR);
          }
        }
        // bind download delegate
        try {
          this.controllerMeow.setDownloadDelegate(getMyDawn().delegate);
          meow(`setDownloadDelegate for the new tab!`, 'MooSoloWeb][onControllerAttached');
        } catch (e) {
          meow(`setDownloadDelegate error: ${e}`, 'MooSoloWeb][onControllerAttached', meowLevel.ERROR);
        }
        // Set Default error page
        try {
          this.controllerMeow.setErrorPageEnabled(true);
        } catch (e) {
          meow(`Failed: ${e}`, 'MooSoloWeb][onControllerAttached', meowLevel.ERROR);
        }
        // Set intelligent tracking prevention
        try {
          this.controllerMeow.enableIntelligentTrackingPrevention(intelligentTrackingPrevention());
        } catch (e) {
          meow(`enableIntelligentTrackingPrevention error: ${e}`, 'MooSoloWeb][onControllerAttached', meowLevel.ERROR);
        }
        // Load if is a web (Not sidebar panels).
        if (this.autoLoadUrlOnControllerAttached) {
          try {
            this.controllerMeow.loadUrl(this.url);
          } catch (e) {
            meow('onControllerAttached loadUrl error: ' + e, 'MooSoloWeb][onControllerAttached', meowLevel.ERROR);
          }
        }
      })
      .onWindowExit(() => {
        this.onWindowExit();
      })
      .borderRadius(this.radius);
  }

  /**
   * Register UA-CH metadata for the UA this controller is actually using.
   * Called on attach, on every page begin, and on SETTINGS_UA_REFRESH so that an app-level UA change is picked up.
   */
  applyClientHints() {
    applyUserAgentClientHints(this.controllerMeow);
  }

  /**
   * An app-level UA change affects controllers without a per-controller UA. Register metadata
   * immediately instead of waiting for onPageBegin, which can be too late for the navigation
   * that uses the new UA.
   */
  @Monitor('myApp.crossAppMessageTunnel')
  receiveMessage() {
    if (this.myApp.crossAppMessageTunnel?.type == meowAppMessageType.SETTINGS_UA_REFRESH) {
      this.applyClientHints();
    }
  }

  /**
   * Update the URL of the web component.
   */
  updateUrl() {
    try {
      this.realUrl = this.controllerMeow.getUrl();
    } catch (e) {
      console.error('[MooSoloWeb] onProgressChange error: ' + e);
    }
    this.onUrlUpdate(this.realUrl);
  }
}
