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
import { meowUiHost } from "../../../hosts/system/windows/classes/meowUiHost";
import { WoofUniFrame } from "../../WoofUniFrame";

@ComponentV2
struct WoofPermissionsPanel {
  @Param @Require controller: CustomDialogController;
  @Param @Require myUi: meowUiHost;
  // Info
  data: OnPermissionRequestEvent | undefined;
  tabInfo: meowTabInfo | undefined;
  @Local desc: string[] = [];
  @Local allowed: string[] = [];
  @Local denied: string[] = [];

  aboutToAppear(): void {
    const req = this.myUi.myDialog.lastRequest;
    if (req) {
      this.data = (req.param as [OnPermissionRequestEvent, meowTabInfo])[0];
      this.tabInfo = (req.param as [OnPermissionRequestEvent, meowTabInfo])[1];
      if (this.data) {
        this.desc = this.parsePermissionReq(this.data);
      }
    }
  }

  build() {
    WoofUniFrame({
      controller: this.controller, title: $r('app.string.WebPermissions_title'), myUi: this.myUi,
      aboutToClose: () => {
        if (this.desc.length > 0) {
          // Throw all remainings into denied
          this.denied.push(...this.desc);
          this.desc = [];
          this.checkSubmit();
        }
      }
    }) {
      Column({ space: standardSpacing * 0.75 }) {
        Text(this.data?.request.getOrigin()).attributeModifier(new MooTextModifier()).width('100%').padding(standardSpacing * 0.5).opacity(0.75);
        Repeat(this.desc)
          .each((item: RepeatItem<string>) => {
            UniContentCard({ space: standardSpacing }) {
              Text($r('app.string.WebPermissions_desc_'.concat(item.item))).attributeModifier(new MooTextModifier()).width('100%').padding(standardSpacing * 0.25);
              // Allow deny buttons
              UniRowOfCapsuleButtons() {
                MooCapsuleButton({
                  text: $r('app.string.General_allow'),
                  needDoubleConfirm: true,
                  clickAction: () => {
                    this.allowed.push(item.item);
                    animateToImmediately(defaultAnimation(), () => {
                      this.desc.splice(item.index, 1);
                    });
                    this.checkSubmit();
                  }
                });
                MooCapsuleButton({
                  text: $r('app.string.General_deny'),
                  needDoubleConfirm: true,
                  clickAction: () => {
                    this.denied.push(item.item);
                    animateToImmediately(defaultAnimation(), () => {
                      this.desc.splice(item.index, 1);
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
                    this.allowed.push(item.item);
                    animateToImmediately(defaultAnimation(), () => {
                      this.desc.splice(item.index, 1);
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
                    this.denied.push(item.item);
                    animateToImmediately(defaultAnimation(), () => {
                      this.desc.splice(item.index, 1);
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

  async checkSubmit() {
    if (this.desc.length > 0) {
      // Not yet.
      return;
    }
    // Remember
    for (const per of this.allowed) {
      if (!(this.tabInfo!.allowedWebPermissions.includes(per))) {
        this.tabInfo!.allowedWebPermissions.push(per);
      }
    }
    // Request permissions from system
    await requestUserPermissionFromProtectedResourceTypes(this.getUIContext().getHostContext() as common.UIAbilityContext, this.allowed);
    // Submit
    this.data?.request.grant(this.allowed);
    meow(`Granted: [${this.allowed}], denied: [${this.denied}]`, 'WoofPermissions][checkSubmit', meowLevel.WARN);
    this.controller.close();
  }

  parsePermissionReq(event: OnPermissionRequestEvent) {
    const p: string[] = [];
    for (const permission of event.request.getAccessibleResource()) {
      if (this.tabInfo!.allowedWebPermissions.includes(permission)) {
        this.allowed.push(permission);
      } else if (this.tabInfo!.autoDenyWebPermissions.includes(permission)) {
        this.denied.push(permission);
      } else {
        p.push(permission); // Push to ask if not remembered to allow
      }
    }
    return p;
  }
}

@CustomDialog
export struct WoofPermissionsDialog {
  controller: CustomDialogController;
  @Require myUi: meowUiHost;

  build() {
    WoofPermissionsPanel({ controller: this.controller, myUi: this.myUi });
  }
}
