import { common } from "@kit.AbilityKit";
import { requestUserPermission } from "../../../catstypicalframework/utils/permission";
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
struct WoofLocationPanel {
  @Param @Require controller: CustomDialogController;
  @Param @Require myUi: meowUiHost;
  // Info
  @Local data: OnGeolocationShowEvent | undefined;
  tabInfo: meowTabInfo | undefined;
  @Local alreadyResolved: boolean = false;

  aboutToAppear(): void {
    const req = this.myUi.myDialog.lastRequest;
    if (req) {
      this.data = (req.param as [OnGeolocationShowEvent, meowTabInfo])[0];
      this.tabInfo = (req.param as [OnGeolocationShowEvent, meowTabInfo])[1];
    }
  }

  build() {
    WoofUniFrame({
      controller: this.controller, title: $r('app.string.Geolocation_title'), myUi: this.myUi,
      aboutToClose: () => {
        if (this.alreadyResolved) return;
        this.data?.geolocation.invoke(this.data.origin, false, false);
      }
    }) {
      Column() {
        UniContentCard({ roundedRadius: defaultInnerRadius, space: standardSpacing }) {
          Text(`󰆳  ${this.data?.origin}`).attributeModifier(new MooTextModifier()).width('100%');
          // Allow deny buttons
          UniRowOfCapsuleButtons() {
            MooCapsuleButton({
              text: $r('app.string.General_allow'),
              needDoubleConfirm: true,
              clickAction: async () => {
                await this.requestPermissionFromSystem();
                this.data?.geolocation.invoke(this.data.origin, true, false);
                this.alreadyResolved = true;
                this.controller.close();
              }
            });
            MooCapsuleButton({
              text: $r('app.string.General_deny'),
              needDoubleConfirm: true,
              clickAction: () => {
                this.data?.geolocation.invoke(this.data.origin, false, false);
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
              clickAction: async () => {
                this.rememberSessionPolicy(WebPermissionOption.AUTO_PERMIT);
                persistDomainWebPermission(this.data?.origin, WebPermissionEntry.GEOLOCATION, WebPermissionOption.AUTO_PERMIT);
                await this.requestPermissionFromSystem();
                this.data?.geolocation.invoke(this.data.origin, true, false);
                this.alreadyResolved = true;
                this.controller.close();
              }
            });
            MooCapsuleButton({
              text: $r('app.string.General_deny_persisted'),
              needDoubleConfirm: true,
              clickAction: () => {
                this.rememberSessionPolicy(WebPermissionOption.AUTO_DENY);
                persistDomainWebPermission(this.data?.origin, WebPermissionEntry.GEOLOCATION, WebPermissionOption.AUTO_DENY);
                this.data?.geolocation.invoke(this.data.origin, false, false);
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
      this.tabInfo.geolocationPolicy = policy;
    }
  }

  async requestPermissionFromSystem() {
    await requestUserPermission(this.getUIContext().getHostContext() as common.UIAbilityContext, ['ohos.permission.LOCATION', 'ohos.permission.APPROXIMATELY_LOCATION']);
  }
}

@CustomDialog
export struct WoofWebGeolocationDialog {
  controller: CustomDialogController;
  @Require myUi: meowUiHost;

  build() {
    WoofLocationPanel({ controller: this.controller, myUi: this.myUi });
  }
}
