import lazy { WoofAlertCard } from '../../dialogs/web/window/WoofAlert';
import lazy { WoofConfirmCard } from '../../dialogs/web/window/WoofConfirm';
import lazy { WoofPromptCard } from '../../dialogs/web/window/WoofPrompt';
import lazy { WoofHttpAuthCard } from '../../dialogs/web/misc/WoofHttpAuth';
import lazy { WoofSslErrorCard } from '../../dialogs/web/misc/WoofSslError';
import lazy { WoofWebGeolocationCard } from '../../dialogs/web/permissions/WoofLocation';
import lazy { WoofPermissionsCard } from '../../dialogs/web/permissions/WoofPermissions';
import lazy { WoofRequestScreenCaptureCard } from '../../dialogs/web/permissions/WoofRequestScreenCapture';
import { meowWebDialogRequest } from '../../hosts/system/dialogs/classes/meowWebDialogManager';
import { openDialogRequestType } from '../../hosts/system/dialogs/classes/meowDialogManager';
import { meowUiHost } from '../../hosts/system/windows/classes/meowUiHost';
import { defaultRoundedRadius } from '../../catstypicalframework/utils/ui';
import { standardSpacing } from '../constants';
import { defaultAnimation } from '../settings';

/**
 * Displays the current tab's pending web dialogs in front of the web area.
 *
 * The cards use in-tree components instead of CustomDialog, so the browser
 * chrome outside the web frame stays usable. A scrim dims only the web area;
 * the queue itself is per window and this layer only shows the current tab.
 */
@ComponentV2
export struct MeowWebDialogLayer {
  @Param @Require myUi: meowUiHost;

  get visibleRequests(): meowWebDialogRequest[] {
    if (!this.myUi.myTabs.currentTab) {
      return [];
    }
    return this.myUi.myWebDialog.requestsForTab(this.myUi.myTabs.currentTab);
  }

  get show(): boolean {
    return this.visibleRequests.length > 0;
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // Dim the web area only. The title bar and side area are outside this layer.
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(Color.Black)
        .opacity(0.5)
        .hitTestBehavior(this.show ? HitTestMode.Default : HitTestMode.None);

      Stack({ alignContent: Alignment.Center }) {
        List({ space: standardSpacing }) {
          Repeat(this.visibleRequests)
            .each((item: RepeatItem<meowWebDialogRequest>) => {
              ListItem() {
                if (item.item.target == openDialogRequestType.ALERT) {
                  WoofAlertCard({ request: item.item, myUi: this.myUi });
                } else if (item.item.target == openDialogRequestType.CONFIRM) {
                  WoofConfirmCard({ request: item.item, myUi: this.myUi });
                } else if (item.item.target == openDialogRequestType.PROMPT) {
                  WoofPromptCard({ request: item.item, myUi: this.myUi });
                } else if (item.item.target == openDialogRequestType.SSL_ERROR) {
                  WoofSslErrorCard({ request: item.item, myUi: this.myUi });
                } else if (item.item.target == openDialogRequestType.WEB_PERMISSIONS) {
                  WoofPermissionsCard({ request: item.item, myUi: this.myUi });
                } else if (item.item.target == openDialogRequestType.SCREEN_CAPTURE) {
                  WoofRequestScreenCaptureCard({ request: item.item, myUi: this.myUi });
                } else if (item.item.target == openDialogRequestType.WEB_GEOLOCATION) {
                  WoofWebGeolocationCard({ request: item.item, myUi: this.myUi });
                } else if (item.item.target == openDialogRequestType.HTTP_AUTH) {
                  WoofHttpAuthCard({ request: item.item, myUi: this.myUi });
                }
              }
              .opacity(item.item.appeared ? 1 : 0)
              .animation(defaultAnimation())
              .onAppear(() => {
                if (!item.item.appeared) {
                  animateToImmediately(defaultAnimation(), () => {
                    item.item.appeared = true;
                  });
                }
              });
            })
            .key((item) => item.id)
            .virtualScroll();
        }
        .width('100%')
        .constraintSize({ maxWidth: 420, maxHeight: '100%' })
        .height('auto')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .borderRadius(defaultRoundedRadius)
        .clip(true)
        .hitTestBehavior(this.show ? HitTestMode.Default : HitTestMode.None);
      }
      .width('100%')
      .height('100%')
      .padding(standardSpacing)
      .hitTestBehavior(HitTestMode.None);
    }
    .width('100%')
    .height('100%')
    .opacity(this.show ? 1 : 0)
    .animation(defaultAnimation())
    .hitTestBehavior(this.show ? HitTestMode.Default : HitTestMode.None);
  }
}
