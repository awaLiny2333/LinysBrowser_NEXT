import lazy { meow, meowLevel } from "../../../catstypicalframework/utils/catsLogger";
import { copyText } from "../../../catstypicalframework/utils/clipboard";
import { MooTextButton } from "../../../components/common/MooTextButton";
import { MooTextInputV2 } from "../../../components/common/MooTextInputV2";
import { standardComponentHeight, standardSpacing } from "../../../components/constants";
import { meowUiHost } from "../../../hosts/system/windows/classes/meowUiHost";
import { getCreateMyApp } from "../../../hosts/system/windows/scripts/helpers";
import { WoofUniFrame } from "../../WoofUniFrame";

@ComponentV2
struct PermissionSettingsPanel {
  // Hosts
  @Param @Require myUi: meowUiHost;
  // Local
  @Local list: string[] = [];
  @Local searchKey: string = '';
  searchInputId: string = `WoofPermissionSettings_search_${Date.now().toString(16)}`;

  aboutToAppear(): void {
    // If with params (Opened this when browsing something)
    if (this.myUi.myDialog.lastRequest && this.myUi.myDialog.lastRequest.param) {
      this.searchKey = this.myUi.myDialog.lastRequest.param as string;
      this.search();
    }
  }

  build() {
    Stack() {
      // Cookies
      List() {
        if (this.list.length > 0) {
          Repeat(this.list)
            .each((item) => {
              ListItem() {
                MooTextButton({
                  text: item.item, clickAction: () => {
                    copyText(item.item);
                  }
                });
              };
            });
        } else {
          MooTextButton({ text: $r('app.string.General_empty') });
        }
      }
      .height('auto')
      .width('100%')
      .margin({ bottom: standardComponentHeight * 2 + standardSpacing * 2 });

      // Bottom bar
      Column({ space: standardSpacing }) {
        // Address bar
        MooTextInputV2({
          icon: $r('sys.symbol.magnifyingglass'),
          text: this.searchKey,
          placeholder: '',
          myId: this.searchInputId,
          onChange: (value) => {
            this.searchKey = value;
            // this.search();
          },
          onSubmit: () => {
            this.search();
            setTimeout(() => {
              this.focusInput();
            }, 10);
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

  /**
   * Search!
   */
  search() {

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
