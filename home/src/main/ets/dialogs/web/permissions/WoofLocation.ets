import { common } from "@kit.AbilityKit";
import { meow, meowLevel } from "../../../catstypicalframework/utils/catsLogger";
import { requestUserPermission } from "../../../catstypicalframework/utils/permission";
import { defaultInnerRadius } from "../../../catstypicalframework/utils/ui";
import { MooCapsuleButton } from "../../../components/common/MooCapsuleButton";
import { MooTextModifier } from "../../../components/common/MooTextModifier";
import { UniContentCard } from "../../../components/common/UniContentCard";
import { UniRowOfCapsuleButtons } from "../../../components/common/UniRowOfCapsuleButtons";
import { standardSpacing, WebPermissionEntry, WebPermissionOption } from "../../../components/constants";
import { meowTabInfo } from "../../../hosts/app/tabs/classes/meowTabInfo";
import { persistDomainWebPermission } from "../../../hosts/app/tabs/scripts/permissions";
import { meowWebDialogRequest } from "../../../hosts/system/dialogs/classes/meowWebDialogManager";
import { meowUiHost } from "../../../hosts/system/windows/classes/meowUiHost";
import { WoofWebCardFrame } from "../../WoofWebCardFrame";

@ComponentV2
export struct WoofWebGeolocationCard {
  @Param @Require request: meowWebDialogRequest;
  @Param @Require myUi: meowUiHost;

  get data(): OnGeolocationShowEvent {
    return (this.request.param as [OnGeolocationShowEvent, meowTabInfo])[0];
  }

  get tabInfo(): meowTabInfo {
    return (this.request.param as [OnGeolocationShowEvent, meowTabInfo])[1];
  }

  build() {
    WoofWebCardFrame({
      title: $r('app.string.Geolocation_title'),
      onClose: () => {
        this.deny();
      }
    }) {
      Column() {
        UniContentCard({ roundedRadius: defaultInnerRadius, space: standardSpacing }) {
          Text(`󰆳  ${this.data.origin}`).attributeModifier(new MooTextModifier()).width('100%');
          // Allow deny buttons
          UniRowOfCapsuleButtons() {
            MooCapsuleButton({
              text: $r('app.string.General_allow'),
              needDoubleConfirm: true,
              clickAction: () => {
                this.allow();
              }
            });
            MooCapsuleButton({
              text: $r('app.string.General_deny'),
              needDoubleConfirm: true,
              clickAction: () => {
                this.deny();
              }
            });
          };
          // Persisted allow / deny
          UniRowOfCapsuleButtons({ vertical: !this.myUi.myLayout.wideMode }) {
            MooCapsuleButton({
              text: $r('app.string.General_allow_persisted'),
              needDoubleConfirm: true,
              clickAction: () => {
                this.allow(true);
              }
            });
            MooCapsuleButton({
              text: $r('app.string.General_deny_persisted'),
              needDoubleConfirm: true,
              clickAction: () => {
                this.deny(true);
              }
            });
          };
        };
      }.padding(standardSpacing);
    };
  }

  async allow(persisted: boolean = false) {
    if (this.request.resolved) {
      return;
    }
    this.request.resolved = true;
    try {
      if (persisted) {
        this.rememberSessionPolicy(WebPermissionOption.AUTO_PERMIT);
        persistDomainWebPermission(this.data.origin, WebPermissionEntry.GEOLOCATION, WebPermissionOption.AUTO_PERMIT);
      }
      await this.requestPermissionFromSystem();
      this.data.geolocation.invoke(this.data.origin, true, false);
    } catch (e) {
      meow(`Failed to allow geolocation: ${e}`, 'WoofWebGeolocationCard][allow', meowLevel.ERROR);
    } finally {
      this.myUi.myWebDialog.remove(this.request.id);
    }
  }

  deny(persisted: boolean = false) {
    if (this.request.resolved) {
      return;
    }
    this.request.resolved = true;
    try {
      if (persisted) {
        this.rememberSessionPolicy(WebPermissionOption.AUTO_DENY);
        persistDomainWebPermission(this.data.origin, WebPermissionEntry.GEOLOCATION, WebPermissionOption.AUTO_DENY);
      }
      this.data.geolocation.invoke(this.data.origin, false, false);
    } catch (e) {
      meow(`Failed to deny geolocation: ${e}`, 'WoofWebGeolocationCard][deny', meowLevel.ERROR);
    } finally {
      this.myUi.myWebDialog.remove(this.request.id);
    }
  }

  rememberSessionPolicy(policy: WebPermissionOption) {
    this.tabInfo.geolocationPolicy = policy;
  }

  async requestPermissionFromSystem() {
    await requestUserPermission(this.getUIContext().getHostContext() as common.UIAbilityContext, ['ohos.permission.LOCATION', 'ohos.permission.APPROXIMATELY_LOCATION']);
  }
}
