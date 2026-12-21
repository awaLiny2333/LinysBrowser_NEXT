import lazy { WoofAlertCard } from '../../dialogs/web/window/WoofAlert';
import lazy { WoofConfirmCard } from '../../dialogs/web/window/WoofConfirm';
import lazy { WoofPromptCard } from '../../dialogs/web/window/WoofPrompt';
import lazy { WoofHttpAuthCard } from '../../dialogs/web/misc/WoofHttpAuth';
import lazy { WoofSslErrorCard } from '../../dialogs/web/misc/WoofSslError';
import lazy { WoofWebGeolocationCard } from '../../dialogs/web/permissions/WoofLocation';
import lazy { WoofProtectedResourcesCard } from '../../dialogs/web/permissions/WoofProtectedResources';
import lazy { WoofRequestScreenCaptureCard } from '../../dialogs/web/permissions/WoofRequestScreenCapture';
import { meowWebDialogRequest } from '../../hosts/system/dialogs/classes/meowWebDialogManager';
import { openDialogRequestType } from '../../hosts/system/dialogs/classes/meowDialogManager';
import { meowUiHost } from '../../hosts/system/windows/classes/meowUiHost';
import { defaultRoundedRadius } from '../../catstypicalframework/utils/ui';
import { standardSpacing } from '../constants';
import { defaultAnimation } from '../settings';

/**
 * Displays the current tab's web dialogs that have not been handled yet over the
 * web area.
 *
 * The cards are normal components in the page tree, not CustomDialog instances,
 * so the title bar and side area outside the web frame stay usable. A
 * semi-transparent black layer dims only the web area; the queue is kept per
 * window and this layer shows only the current tab's requests.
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
          ForEach(this.visibleRequests, (item: meowWebDialogRequest) => {
            ListItem() {
              if (item.target == openDialogRequestType.ALERT) {
                WoofAlertCard({ request: item, myUi: this.myUi });
              } else if (item.target == openDialogRequestType.CONFIRM) {
                WoofConfirmCard({ request: item, myUi: this.myUi });
              } else if (item.target == openDialogRequestType.PROMPT) {
                WoofPromptCard({ request: item, myUi: this.myUi });
              } else if (item.target == openDialogRequestType.SSL_ERROR) {
                WoofSslErrorCard({ request: item, myUi: this.myUi });
              } else if (item.target == openDialogRequestType.PROTECTED_RESOURCES) {
                WoofProtectedResourcesCard({ request: item, myUi: this.myUi });
              } else if (item.target == openDialogRequestType.SCREEN_CAPTURE) {
                WoofRequestScreenCaptureCard({ request: item, myUi: this.myUi });
              } else if (item.target == openDialogRequestType.WEB_GEOLOCATION) {
                WoofWebGeolocationCard({ request: item, myUi: this.myUi });
              } else if (item.target == openDialogRequestType.HTTP_AUTH) {
                WoofHttpAuthCard({ request: item, myUi: this.myUi });
              }
            }
            .opacity(item.appeared ? 1 : 0)
            .animation(defaultAnimation())
            .onAppear(() => {
              if (!item.appeared) {
                animateToImmediately(defaultAnimation(), () => {
                  item.appeared = true;
                });
              }
            });
          }, (item: meowWebDialogRequest) => item.id);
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
