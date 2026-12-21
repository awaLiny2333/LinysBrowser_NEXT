/**
 * Theoratically the 'Permissions' in 'WoofPermissions' only refers to 'Protected Resources' in web.
 */

import { common } from "@kit.AbilityKit";
import { meow, meowLevel } from "../../../catstypicalframework/utils/catsLogger";
import { requestUserPermissionFromProtectedResourceTypes } from "../../../catstypicalframework/utils/permission";
import { MooCapsuleButton } from "../../../components/common/MooCapsuleButton";
import { MooTextModifier } from "../../../components/common/MooTextModifier";
import { UniContentCard } from "../../../components/common/UniContentCard";
import { UniRowOfCapsuleButtons } from "../../../components/common/UniRowOfCapsuleButtons";
import { protectedResourcesWebPermission, standardSpacing, WebPermissionOption } from "../../../components/constants";
import { defaultAnimation } from "../../../components/settings";
import { meowTabInfo } from "../../../hosts/app/tabs/classes/meowTabInfo";
import { persistDomainWebPermission } from "../../../hosts/app/tabs/scripts/permissions";
import { meowWebDialogRequest } from "../../../hosts/system/dialogs/classes/meowWebDialogManager";
import { meowUiHost } from "../../../hosts/system/windows/classes/meowUiHost";
import { WoofWebCardFrame } from "../../WoofWebCardFrame";

@ComponentV2
export struct WoofPermissionsCard {
  @Param @Require request: meowWebDialogRequest;
  @Param @Require myUi: meowUiHost;

  get data(): OnPermissionRequestEvent {
    return (this.request.param as [OnPermissionRequestEvent, meowTabInfo])[0];
  }

  get tabInfo(): meowTabInfo {
    return (this.request.param as [OnPermissionRequestEvent, meowTabInfo])[1];
  }

  aboutToAppear(): void {
    if (!this.request.permissionsInitialized) {
      this.parsePermissionReq(this.data);
      this.request.permissionsInitialized = true;
    }
  }

  build() {
    WoofWebCardFrame({
      title: $r('app.string.WebPermissions_title'),
      onClose: () => {
        this.cancel();
      }
    }) {
      Column({ space: standardSpacing * 0.75 }) {
        Text(this.data.request.getOrigin()).attributeModifier(new MooTextModifier()).width('100%').padding(standardSpacing * 0.5).opacity(0.75);
        Repeat(this.request.remainingPermissions)
          .each((item: RepeatItem<string>) => {
            UniContentCard({ space: standardSpacing }) {
              Text($r('app.string.WebPermissions_desc_'.concat(item.item))).attributeModifier(new MooTextModifier()).width('100%').padding(standardSpacing * 0.25);
              // Allow deny buttons
              UniRowOfCapsuleButtons() {
                MooCapsuleButton({
                  text: $r('app.string.General_allow'),
                  needDoubleConfirm: true,
                  clickAction: () => {
                    this.request.allowedPermissions.push(item.item);
                    animateToImmediately(defaultAnimation(), () => {
                      this.request.remainingPermissions.splice(item.index, 1);
                    });
                    this.checkSubmit();
                  }
                });
                MooCapsuleButton({
                  text: $r('app.string.General_deny'),
                  needDoubleConfirm: true,
                  clickAction: () => {
                    this.request.deniedPermissions.push(item.item);
                    animateToImmediately(defaultAnimation(), () => {
                      this.request.remainingPermissions.splice(item.index, 1);
                    });
                    this.checkSubmit();
                  }
                });
              };
              // Persisted allow / deny
              UniRowOfCapsuleButtons({ vertical: !this.myUi.myLayout.wideMode }) {
                MooCapsuleButton({
                  text: $r('app.string.General_allow_persisted'),
                  needDoubleConfirm: true,
                  clickAction: () => {
                    this.request.allowedPermissions.push(item.item);
                    animateToImmediately(defaultAnimation(), () => {
                      this.request.remainingPermissions.splice(item.index, 1);
                    });

                    // Persistence
                    this.rememberSessionPermission(item.item, true);
                    this.persistWebPermission(item.item, WebPermissionOption.AUTO_PERMIT);

                    this.checkSubmit();
                  }
                });
                MooCapsuleButton({
                  text: $r('app.string.General_deny_persisted'),
                  needDoubleConfirm: true,
                  clickAction: () => {
                    this.request.deniedPermissions.push(item.item);
                    animateToImmediately(defaultAnimation(), () => {
                      this.request.remainingPermissions.splice(item.index, 1);
                    });

                    // Persistence
                    this.rememberSessionPermission(item.item, false);
                    this.persistWebPermission(item.item, WebPermissionOption.AUTO_DENY);

                    this.checkSubmit();
                  }
                });
              };
            };
          });
      }.padding(standardSpacing);
    };
  }

  /**
   * Syncs a permission into the current tab's in-memory allowed / auto-deny lists.
   */
  rememberSessionPermission(permission: string, allowed: boolean) {
    const tab = this.tabInfo;
    if (!tab) {
      return;
    }
    const targetList = allowed ? tab.allowedWebPermissions : tab.autoDenyWebPermissions;
    const oppositeList = allowed ? tab.autoDenyWebPermissions : tab.allowedWebPermissions;
    if (!targetList.includes(permission)) {
      targetList.push(permission);
    }
    let oppositeIndex = oppositeList.indexOf(permission);
    while (oppositeIndex >= 0) {
      oppositeList.splice(oppositeIndex, 1);
      oppositeIndex = oppositeList.indexOf(permission);
    }
  }

  /**
   * Persists the given permission option of the current origin into settings.
   */
  persistWebPermission(permission: string, option: WebPermissionOption) {
    const permissionType = protectedResourcesWebPermission.get(permission);
    if (permissionType === undefined) {
      meow(`Cannot persist permission: unmapped protected resource [${permission}].`, 'WoofPermissions][persistWebPermission', meowLevel.WARN);
      return;
    }
    persistDomainWebPermission(this.data?.request.getOrigin(), permissionType, option);
  }

  /**
   * Closing the card denies whatever is still pending.
   */
  cancel() {
    if (this.request.resolved) {
      return;
    }
    if (this.request.remainingPermissions.length > 0) {
      // Throw all remainings into denied
      this.request.deniedPermissions.push(...this.request.remainingPermissions);
      this.request.remainingPermissions = [];
      this.checkSubmit();
    }
  }

  async checkSubmit() {
    if (this.request.remainingPermissions.length > 0) {
      // Not yet.
      return;
    }
    if (this.request.resolved) {
      return;
    }
    this.request.resolved = true;

    try {
      // Remember
      for (const per of this.request.allowedPermissions) {
        if (!this.tabInfo.allowedWebPermissions.includes(per)) {
          this.tabInfo.allowedWebPermissions.push(per);
        }
      }
      // Request permissions from system
      await requestUserPermissionFromProtectedResourceTypes(this.getUIContext().getHostContext() as common.UIAbilityContext, this.request.allowedPermissions);
      // Submit
      this.data.request.grant(this.request.allowedPermissions);
      meow(`Granted: [${this.request.allowedPermissions}], denied: [${this.request.deniedPermissions}]`, 'WoofPermissions][checkSubmit', meowLevel.WARN);
    } catch (e) {
      meow(`Failed to submit web permissions: ${e}`, 'WoofPermissions][checkSubmit', meowLevel.ERROR);
    } finally {
      this.myUi.myWebDialog.remove(this.request.id);
    }
  }

  parsePermissionReq(event: OnPermissionRequestEvent) {
    for (const permission of event.request.getAccessibleResource()) {
      if (this.tabInfo.allowedWebPermissions.includes(permission)) {
        this.request.allowedPermissions.push(permission);
      } else if (this.tabInfo.autoDenyWebPermissions.includes(permission)) {
        this.request.deniedPermissions.push(permission);
      } else {
        this.request.remainingPermissions.push(permission); // Push to ask if not remembered to allow
      }
    }
  }
}
