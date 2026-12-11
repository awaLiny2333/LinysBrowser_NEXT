import lazy { meow, meowLevel } from "../../../catstypicalframework/utils/catsLogger";
import { defaultRoundedRadius } from "../../../catstypicalframework/utils/ui";
import { MooCapsuleButton } from "../../../components/common/MooCapsuleButton";
import { MooTextButton } from "../../../components/common/MooTextButton";
import { MooTextInputV2 } from "../../../components/common/MooTextInputV2";
import { MooTextModifier } from "../../../components/common/MooTextModifier";
import { UniContentCard } from "../../../components/common/UniContentCard";
import { UniRowOfCapsuleButtons } from "../../../components/common/UniRowOfCapsuleButtons";
import { meowFlexOptions, meowThemeColorType, standardComponentHeight, standardSpacing, WebPermissionEntry, webPermissionEntryTypeCount, WebPermissionOption, webPermissionOptionsList, webPermissionOptionsResourceStrList } from "../../../components/constants";
import { defaultAnimation, getColor, getMySettings, useEffects } from "../../../components/settings";
import { meowUiHost } from "../../../hosts/system/windows/classes/meowUiHost";
import { getCreateMyApp } from "../../../hosts/system/windows/scripts/helpers";
import { meowManagedSettings } from "../../../hosts/userdata/settings/classes/meowManagedSettings";
import { WoofUniFrame } from "../../WoofUniFrame";

@ComponentV2
struct PermissionSettingsPanel {
  // Hosts
  @Param @Require myUi: meowUiHost;
  // Local
  @Local mySettings: meowManagedSettings = getMySettings();
  @Local list: [string, string][] = this.mySettings.settingsData[89].value as [string, string][];
  @Local searchKey: string = '';
  @Local addDomainText: string = '';
  searchInputId: string = `WoofPermissionSettings_search_${Date.now().toString(16)}`;
  firstVisibleIndex: number = 0; // The index of the currently topmost visible item, updated by List.onScrollIndex.
  listScroller: Scroller = new Scroller();
  // Meow
  selectOptionsList: SelectOption[] = [{ value: $r('app.string.Settings_category_security_permissions_auto_permit') }, { value: $r('app.string.Settings_category_security_permissions_auto_deny') }, { value: $r('app.string.Settings_category_security_permissions_ask_each_time') }];

  aboutToAppear(): void {
    // If with params (Opened this when browsing something)
    if (this.myUi.myDialog.lastRequest && this.myUi.myDialog.lastRequest.param) {
      this.searchKey = this.myUi.myDialog.lastRequest.param as string;
      this.searchNext();
    }
  }

  build() {
    Stack() {
      // Cookies
      List({ space: standardSpacing, scroller: this.listScroller }) {
        if (this.list.length > 0) {
          Repeat(this.list)
            .each((item) => {
              ListItem() {
                // Components in the list
                UniContentCard({ title: item.item[0], icon: $r('sys.symbol.lock'), expanded: true, shiftBackgroundColor: !useEffects() }) {
                  Flex(meowFlexOptions) {
                    Row({ space: standardSpacing }) {
                      Text($r('app.string.Settings_category_security_permissions_entry_midi')).attributeModifier(new MooTextModifier());
                      this.permissionSelect(item, WebPermissionEntry.MIDI);
                    };
                    Row({ space: standardSpacing }) {
                      Text($r('app.string.Settings_category_security_permissions_entry_video')).attributeModifier(new MooTextModifier());
                      this.permissionSelect(item, WebPermissionEntry.VIDEO);
                    };
                    Row({ space: standardSpacing }) {
                      Text($r('app.string.Settings_category_security_permissions_entry_audio')).attributeModifier(new MooTextModifier());
                      this.permissionSelect(item, WebPermissionEntry.AUDIO);
                    };
                    Row({ space: standardSpacing }) {
                      Text($r('app.string.Settings_category_security_permissions_entry_sensor')).attributeModifier(new MooTextModifier());
                      this.permissionSelect(item, WebPermissionEntry.SENSOR);
                    };
                    Row({ space: standardSpacing }) {
                      Text($r('app.string.Settings_category_security_permissions_entry_sslError')).attributeModifier(new MooTextModifier());
                      this.permissionSelect(item, WebPermissionEntry.SSL_ERROR);
                    };
                    Row({ space: standardSpacing }) {
                      Text($r('app.string.Settings_category_security_permissions_entry_geolocation')).attributeModifier(new MooTextModifier());
                      this.permissionSelect(item, WebPermissionEntry.GEOLOCATION);
                    };
                    Row({ space: standardSpacing }) {
                      Text($r('app.string.Settings_category_security_permissions_entry_screenCapture')).attributeModifier(new MooTextModifier());
                      this.permissionSelect(item, WebPermissionEntry.SCREEN_CAPTURE);
                    };
                  }.direction(Direction.Rtl);

                  MooCapsuleButton({
                    text: $r('app.string.General_delete'),
                    needDoubleConfirm: true,
                    clickAction: () => {
                      // Delete this item from the list
                      animateToImmediately(defaultAnimation(), () => {
                        this.list.splice(item.index, 1);
                      });
                      this.mySettings.requestSaveToDisk();
                    }
                  });
                };
              };
            });
        } else {
          MooTextButton({ text: $r('app.string.General_empty') });
        }
      }
      .borderRadius(defaultRoundedRadius)
      .height('auto')
      .width('100%')
      .margin({ bottom: (standardComponentHeight + standardSpacing) * (this.myUi.myLayout.wideMode ? 2 : 3) })
      .onScrollIndex((start: number) => {
        this.firstVisibleIndex = start; // Keep the topmost visible item up to date.
      });

      // Bottom bar
      Column({ space: standardSpacing }) {
        Row({ space: standardSpacing }) {
          // Address bar
          MooTextInputV2({
            icon: $r('sys.symbol.magnifyingglass'),
            text: this.searchKey,
            myId: this.searchInputId,
            outerAutoExpand: true,
            onChange: (value) => {
              this.searchKey = value;
              // this.search();
            },
            onSubmit: () => {
              this.searchNext();
              setTimeout(() => {
                this.focusInput();
              }, 10);
            }
          });

          if (this.myUi.myLayout.wideMode) {
            this.searchNextLastButtons();
          }
        };

        if (!this.myUi.myLayout.wideMode) {
          this.searchNextLastButtons();
        }

        // Add domain
        MooTextInputV2({
          icon: $r('sys.symbol.plus_square'),
          text: this.addDomainText,
          onChange: (value) => {
            this.addDomainText = value;
          },
          onSubmit: () => {
            this.submitDomain();
          }
        });
      }.alignItems(HorizontalAlign.Start);
    }
    .onAppear(() => {
      this.focusInput();
    })
    .padding(standardSpacing)
    .alignContent(Alignment.Bottom);
  }

  @Builder
  searchNextLastButtons() {
    UniRowOfCapsuleButtons() {
      // Next
      MooCapsuleButton({
        text: $r('app.string.General_next'),
        clickAction: () => {
          this.searchNext();
        }
      });
      // Last
      MooCapsuleButton({
        text: $r('app.string.General_last'),
        clickAction: () => {
          this.searchLast();
        }
      });
    };
  }

  @Builder
  permissionSelect(item: RepeatItem<[string, string]>, type: WebPermissionEntry) {
    Select(this.selectOptionsList)
      .menuBackgroundBlurStyle(useEffects() ? BlurStyle.COMPONENT_ULTRA_THICK : BlurStyle.NONE)
      .menuBackgroundColor(useEffects() ? Color.Transparent : getColor(meowThemeColorType.PRIMARY))
      .selectedOptionFont({ weight: FontWeight.Bold })
      .selectedOptionBgColor(useEffects() ? getColor(meowThemeColorType.PRIMARY) : getColor(meowThemeColorType.SECONDARY))
      .selectedOptionFontColor(getColor(meowThemeColorType.FONT))
      .selected(webPermissionOptionsList.indexOf(item.item[1][type] as WebPermissionOption))
      .value(webPermissionOptionsResourceStrList[webPermissionOptionsList.indexOf(item.item[1][type] as WebPermissionOption)])
      .onSelect((idx) => {
        item.item[1] = item.item[1].substring(0, type) + webPermissionOptionsList[idx] + item.item[1].substring(type + 1);
        this.mySettings.requestSaveToDisk();
      });
  }

  /**
   * Search for the next match below the currently topmost visible item.
   * Does nothing when the search key is empty or no further match exists.
   */
  searchNext() {
    if (!this.searchKey) {
      return;
    }
    const startFrom = this.firstVisibleIndex + 1;
    for (let i = startFrom; i < this.list.length; i++) {
      if (this.list[i][0].includes(this.searchKey)) {
        this.listScroller.scrollToIndex(i, true, ScrollAlign.START);
        return;
      }
    }
    // No further match: do nothing.
  }

  /**
   * Search for the previous match above the currently topmost visible item.
   * Does nothing when the search key is empty or no further match exists.
   */
  searchLast() {
    if (!this.searchKey) {
      return;
    }
    const startFrom = this.firstVisibleIndex - 1;
    for (let i = startFrom; i >= 0; i--) {
      if (this.list[i][0].includes(this.searchKey)) {
        this.listScroller.scrollToIndex(i, true, ScrollAlign.START);
        return;
      }
    }
    // No previous match: do nothing.
  }

  /**
   * Submit this new domain.
   */
  submitDomain() {
    const domain = this.addDomainText.trim();
    if (!domain) {
      return;
    }
    animateToImmediately(defaultAnimation(), () => {
      this.list.push([domain, WebPermissionOption.ASK_EACH_TIME.repeat(webPermissionEntryTypeCount)]);
    });
    this.mySettings.requestSaveToDisk();
  }

  /**
   * Focus input!
   */
  focusInput() {
    try {
      if (getCreateMyApp().freeWindow) {
        this.getUIContext().getFocusController().requestFocus(this.searchInputId);
      }
    } catch (e) {
      meow(`this.getUIContext().getFocusController().requestFocus("${this.searchInputId}"); failed: ${e}`, 'WoofPermissionSettings][Panel', meowLevel.ERROR);
    }
  }
}

@CustomDialog
struct WoofPermissionSettingsDialog {
  controller: CustomDialogController;
  @Require myUi: meowUiHost;

  build() {
    WoofUniFrame({ controller: this.controller, title: $r('app.string.Settings_category_security_permissions'), shiftBackgroundColor: true, myUi: this.myUi, }) {
      PermissionSettingsPanel({ myUi: this.myUi });
    };
  }
}

export { WoofPermissionSettingsDialog };
