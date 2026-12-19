import { defaultInnerRadius } from "../../../catstypicalframework/utils/ui";
import { MooCapsuleButton } from "../../../components/common/MooCapsuleButton";
import { MooTextModifier } from "../../../components/common/MooTextModifier";
import { UniContentCard } from "../../../components/common/UniContentCard";
import { UniRowOfCapsuleButtons } from "../../../components/common/UniRowOfCapsuleButtons";
import { standardSpacing, WebPermissionEntry, WebPermissionOption } from "../../../components/constants";
import { meowTabInfo } from "../../../hosts/app/tabs/classes/meowTabInfo";
import { persistDomainWebPermission } from "../../../hosts/app/tabs/scripts/permissions";
import { meowUiHost } from "../../../hosts/system/windows/classes/meowUiHost";
import { WoofUniFrame } from "../../WoofUniFrame";

@ComponentV2
struct WoofRequestScreenCapturePanel {
  @Param @Require controller: CustomDialogController;
  @Param @Require myUi: meowUiHost;
  // Info
  @Local data: OnScreenCaptureRequestEvent | undefined;
  tabInfo: meowTabInfo | undefined;
  @Local alreadyResolved: boolean = false;

  aboutToAppear(): void {
    const req = this.myUi.myDialog.lastRequest;
    if (req) {
      this.data = (req.param as [OnScreenCaptureRequestEvent, meowTabInfo])[0];
      this.tabInfo = (req.param as [OnScreenCaptureRequestEvent, meowTabInfo])[1];
    }
  }

  build() {
    WoofUniFrame({
      controller: this.controller,
      title: $r('app.string.ScreenCapture_title'),
      myUi: this.myUi,
      aboutToClose: () => {
        if (this.alreadyResolved) return;
        this.data?.handler.deny();
      }
    }) {
      Column() {
        UniContentCard({ roundedRadius: defaultInnerRadius, space: standardSpacing }) {
          Text(`󰕝  ${this.data?.handler.getOrigin()}`).attributeModifier(new MooTextModifier()).width('100%');
          // Allow deny buttons
          UniRowOfCapsuleButtons() {
            MooCapsuleButton({
              text: $r('app.string.General_allow'),
              needDoubleConfirm: true,
              clickAction: () => {
                this.data?.handler.grant({ captureMode: WebCaptureMode.HOME_SCREEN });
                this.alreadyResolved = true;
                this.controller.close();
              }
            });
            MooCapsuleButton({
              text: $r('app.string.General_deny'),
              needDoubleConfirm: true,
              clickAction: () => {
                this.data?.handler.deny();
                this.alreadyResolved = true;
                this.controller.close();
              }
            });
          };
          // Persisted allow / deny
          UniRowOfCapsuleButtons({ vertical: !this.myUi.myLayout.wideMode }) {
            MooCapsuleButton({
              text: $r('app.string.General_allow_persisted'),
              needDoubleConfirm: true,
              clickAction: () => {
                this.rememberSessionPolicy(WebPermissionOption.AUTO_PERMIT);
                persistDomainWebPermission(this.data?.handler.getOrigin(), WebPermissionEntry.SCREEN_CAPTURE, WebPermissionOption.AUTO_PERMIT);
                this.data?.handler.grant({ captureMode: WebCaptureMode.HOME_SCREEN });
                this.alreadyResolved = true;
                this.controller.close();
              }
            });
            MooCapsuleButton({
              text: $r('app.string.General_deny_persisted'),
              needDoubleConfirm: true,
              clickAction: () => {
                this.rememberSessionPolicy(WebPermissionOption.AUTO_DENY);
                persistDomainWebPermission(this.data?.handler.getOrigin(), WebPermissionEntry.SCREEN_CAPTURE, WebPermissionOption.AUTO_DENY);
                this.data?.handler.deny();
                this.alreadyResolved = true;
                this.controller.close();
              }
            });
          };
        };
      }.padding(standardSpacing);
    };
  }

  rememberSessionPolicy(policy: WebPermissionOption) {
    if (this.tabInfo) {
      this.tabInfo.screenCapturePolicy = policy;
    }
  }
}

@CustomDialog
export struct WoofRequestScreenCaptureDialog {
  controller: CustomDialogController;
  @Require myUi: meowUiHost;

  build() {
    WoofRequestScreenCapturePanel({ controller: this.controller, myUi: this.myUi });
  }
}
