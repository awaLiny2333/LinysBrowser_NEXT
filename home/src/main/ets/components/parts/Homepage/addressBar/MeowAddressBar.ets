import lazy { url } from '@kit.ArkTS';
import lazy { meow, meowLevel } from '../../../../catstypicalframework/utils/catsLogger';
import lazy { measureTextWidth } from '../../../../catstypicalframework/utils/ui';
import { endDragUiInAllWindows, meowUiHost } from '../../../../hosts/system/windows/classes/meowUiHost';
import lazy { dropEventToScratchingBoard } from '../../../../hosts/app/scratchingboard/scripts/drop';
import { AddressBarStatuses } from '../../../../hosts/system/windows/scripts/addressBarStatuses';
import { MooTextModifier } from '../../../common/MooTextModifier';
import { fontSizeSmall, meowThemeColorType, standardSpacing, textInputSlimHeight } from '../../../constants';
import { getColor, isPreferRightHand, meowButtonsAddressBarAlways, meowButtonsAddressBarOnFocus, showWindowTitle, useEffects, windowTitleOnAddressBar } from '../../../settings';
import { MeowButtonsSlot } from '../../MeowButtons/MeowButtonsSlot';

/**
 * The address bar.
 *
 * @todo FLUENT Switch between wide and non-wide mode. (Perhaps with custom node?)
 */
@ComponentV2
struct MeowAddressBar {
  // Hosts
  @Param @Require myUi: meowUiHost;
  // Local
  @Local barWidth: number = 10;

  build() {
    Row() {
      if (this.myUi.showAddressBarOverlay && windowTitleOnAddressBar() && showWindowTitle(this.myUi) && this.myUi.myTabs.currentTab?.url) {
        // Overlay title
        Text(this.myUi.myTabs.currentTab?.oneLineDesc)
          .opacity(0.9)
          .backgroundColor(getColor(meowThemeColorType.PRIMARY))
          .textAlign(TextAlign.Center).layoutWeight(1).attributeModifier(new MooTextModifier())
          .padding(standardSpacing).borderRadius(standardSpacing).maxLines(1)
          .hoverEffect(HoverEffect.Highlight)
          .height(useEffects() ? textInputSlimHeight - 1 : textInputSlimHeight)
          .margin(this.myUi.myLayout.wideMode ? { left: standardSpacing * 0.5, right: standardSpacing * 0.5 } : 0)
          .onClick(() => {
            this.myUi.requestHideAddressBarOverlay();
          });
      } else {
        // Space
        if (this.myUi.myLayout.wideMode) {
          Blank().width(standardSpacing * 0.75);
        }

        // Input
        if (this.myUi.addressBarStatus == AddressBarStatuses.SHIFTED) {
          this.AddressInputKeyword();
        } else {
          this.AddressInputNormal();
        }

        if (this.showOnFocusButtons || this.showAlwaysOnButtons) {
          Blank().width(standardSpacing * 0.75);
        }

        // On focus
        if (this.showOnFocusButtons) {
          MeowButtonsSlot(this.myUi, 77);
        }
        // Always on
        if (this.showAlwaysOnButtons) {
          MeowButtonsSlot(this.myUi, 78);
        }

        if (!(this.showOnFocusButtons || this.showAlwaysOnButtons) && this.myUi.myLayout.wideMode) {
          Blank().width(standardSpacing * 0.75);
        }
      }
    }
    .layoutWeight(this.myUi.myLayout.wideMode ? 1 : undefined)
    .direction(isPreferRightHand() ? Direction.Ltr : Direction.Rtl);
  }

  @Builder
  AddressInputKeyword() {
    // Keyword view
    Scroll() {
      Row({ space: standardSpacing }) {
        Repeat(this.myUi.searchKeywordEntries)
          .each((it) => {
            if (this.myUi.searchKeywordEntriesExpanded || it.index == 0) {
              if (this.myUi.searchKeywordEntriesExpanded) {
                Text(`${it.item[0]}`).attributeModifier(new MooTextModifier());
              }
              TextInput({ text: it.item[1], placeholder: '󰒟  ...' })
                .addressBarProps()
                .keyboardAppearance(KeyboardAppearance.IMMERSIVE)
                .id(it.index == 0 ? addressBarId : undefined)
                .width(it.index == 0 && this.hasFreeSpace || !this.myUi.searchKeywordEntriesExpanded ? undefined : 'auto')
                .layoutWeight(it.index == 0 && this.hasFreeSpace || !this.myUi.searchKeywordEntriesExpanded ? 1 : undefined)
                .onFocus(() => {
                  this.myUi.setCurrentFieldContent(it.item[1]);
                  this.myUi.reportAddressBarFocus();
                })
                .onBlur(() => {
                  this.myUi.reportAddressBarBlur();
                })
                .onChange((c) => {
                  it.item[1] = c;
                  try {
                    // The safest way to do so...
                    const newUrl = url.URL.parseURL(this.myUi.addressBarContentMajor);
                    newUrl.params.set(it.item[0], c);
                    this.myUi.setAddressBarContent(newUrl.toString(), false, true);
                  } catch (e) {
                    meow(`Invalid URL: ${this.myUi.addressBarContentMajor}`, 'MeowAddressBar][Keyword][onChange', meowLevel.WARN);
                  }
                  this.myUi.setCurrentFieldContent(it.item[1]);
                })
                .onSubmit(() => this.go())
                .onDragEnter(() => {
                  this.addressBarOnDragEnter();
                })
                .onDragLeave(() => {
                  this.addressBarOnDragLeave();
                })
                .onDrop((event: DragEvent) => {
                  this.addressBarOnDrop(event);
                });
            }
          });
      }
      .padding({ right: 2 })
      .width(this.hasFreeSpace ? this.barWidth : undefined);
    }
    .scrollBar(BarState.Off)
    .layoutWeight(1)
    .scrollable(this.hasFreeSpace ? ScrollDirection.None : ScrollDirection.Horizontal)
    .edgeEffect(EdgeEffect.Spring)
    .onAreaChange((oldValue, newValue) => {
      if (newValue.width != oldValue.width) {
        this.barWidth = newValue.width as number;
      }
    });
  }

  @Builder
  AddressInputNormal() {
    // Normal view
    Row() {
      TextInput({ text: this.myUi.addressBarContentMajor, placeholder: '󰀩  ...' })
        .addressBarProps()
        .keyboardAppearance(KeyboardAppearance.IMMERSIVE)
        .layoutWeight(1)
        .id(addressBarId)
        .onFocus(() => {
          this.myUi.setCurrentFieldContent(this.myUi.addressBarContentMajor);
          this.myUi.reportAddressBarFocus();
        })
        .onBlur(() => {
          this.myUi.reportAddressBarBlur();
        })
        .onChange((c) => {
          this.myUi.setAddressBarContent(c, true, true);
          this.myUi.setCurrentFieldContent(c);
        })
        .onSubmit(() => this.go())
        .onDragEnter(() => {
          this.addressBarOnDragEnter();
        })
        .onDragLeave(() => {
          this.addressBarOnDragLeave();
        })
        .onDrop((event: DragEvent) => {
          this.addressBarOnDrop(event);
        });
    }
    .layoutWeight(1); // with .border, the bare TextInput would appear to be a little bit longer than the actural length. Therefore we need an outer container to limit its size.
  }

  /**
   * Drag handlers for the address bar inputs.
   *
   * The address bar accepts no content. Entering it shows the shared
   * scratchboard prompt (which hides the address bar), and dropping adds the
   * dragged data to the scratchboard instead of the input.
   */
  addressBarOnDragEnter() {
    // The address bar is outside the side area; release its drag block and
    // show the same prompt as the root/side drop areas.
    this.myUi.setSideAreaDragBlock(false);
    this.myUi.setBookmarkDragHover(undefined);
    this.myUi.scheduleDropHover(true, 0);
  }

  addressBarOnDragLeave() {
    // Debounced: if the drag moves on to another target that shows the prompt
    // (root/side), that target's enter callback takes over the timer.
    this.myUi.scheduleDropHover(false);
  }

  addressBarOnDrop(event: DragEvent) {
    endDragUiInAllWindows('address-bar-drop');
    // Handle the drop even if the address bar was still the active target at
    // release time (the next frame would normally route it to the root area).
    dropEventToScratchingBoard(event, this.getUIContext(), this.myUi, 'MeowAddressBar][addressBarOnDrop');
    event.setResult(DragResult.DRAG_SUCCESSFUL);
  }

  /**
   * Submit the search / load request.
   */
  go() {
    this.myUi.submitSearchOrLoad();
    this.myUi.requestAddressBarBlur(this.getUIContext());
  }

  // Getters

  @Computed
  get hasFreeSpace() {
    if (this.myUi.searchKeywordEntries.length == 0) {
      return true;
    }
    let needLength = 0;
    const paddingEachInput = 16 * 2;
    const spaceEachEntry = standardSpacing * 2;
    for (const entry of this.myUi.searchKeywordEntries) {
      needLength += measureTextWidth(entry[0], this.getUIContext(), fontSizeSmall, FontWeight.Normal);
      needLength += measureTextWidth(entry[1] ? entry[1] : '󰒟  ...', this.getUIContext(), fontSizeSmall, FontWeight.Normal);
      needLength += paddingEachInput + spaceEachEntry;
    }
    return this.barWidth - needLength > 0;
  }

  @Computed
  get showOnFocusButtons() {
    return this.myUi.addressBarFocused && meowButtonsAddressBarOnFocus().length > 0;
  }

  @Computed
  get showAlwaysOnButtons() {
    return meowButtonsAddressBarAlways().length > 0;
  }
}

export { MeowAddressBar };

@Extend(TextInput)
function addressBarProps() {
  .padding(useEffects() ? { left: 16, right: 16, top: 8, bottom: 7 } : { left: 16, right: 16, top: 8, bottom: 8 })
  .height(useEffects() ? textInputSlimHeight - 1 : textInputSlimHeight)
  .fontColor(getColor(meowThemeColorType.FONT))
  .caretColor(getColor(meowThemeColorType.FONT))
  .selectedBackgroundColor(getColor(meowThemeColorType.FONT))
  .border(useEffects() ? { width: 1, color: $r('sys.color.icon_fourth') } : { width: 0 })
  .backgroundColor(useEffects() ? $r('app.color.blur_background_contrast') : getColor(meowThemeColorType.PRIMARY));
}

export const addressBarId = 'MeowAddressInput';
