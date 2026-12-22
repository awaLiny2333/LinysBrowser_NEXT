import { defaultInnerRadius } from "../../../catstypicalframework/utils/ui";
import { meowDragArea, meowUiHost } from "../../../hosts/system/windows/classes/meowUiHost";
import { MooSymbolButton } from "../../common/MooSymbolButton";
import { MooSymbolButtonSmall } from "../../common/MooSymbolButtonSmall";
import { MooTextModifier } from "../../common/MooTextModifier";
import { defaultTabsVerticalShrunkWidth, defaultTabsVerticalWidth, meowThemeColorType, mooTextType, standardSpacing } from "../../constants";
import { defaultAnimation, getColor, sideareaShouldBeOnTheRight, sideAreaShrinkAuto, sideAreaShrinkButton, titleBarPositionBottom, useEffects } from "../../settings";
import { shrinkButton } from "../Sidebar/SidebarShrinkButton";

@ComponentV2
struct MeowTabsVertical {
  @Param @Require myUi: meowUiHost;
  // Local
  listController: ListScroller = new ListScroller();

  build() {
    Stack({ alignContent: sideareaShouldBeOnTheRight() ? Alignment.TopStart : Alignment.TopEnd }) {
      Column({ space: standardSpacing * 0.75 }) {
        // Shrink button
        if (sideAreaShrinkButton() && !titleBarPositionBottom()) {
          shrinkButton(this.myUi);
        }

        Column() {
          List({ space: standardSpacing * 0.75, scroller: this.listController }) {
            Repeat(this.myUi.myTabs.tabs)
              .each((item) => {
                ListItem() {
                  // Tab item
                  Row() {
                    Text(item.item.title || 'Meow')
                      .attributeModifier(new MooTextModifier())
                      .textAlign(sideareaShouldBeOnTheRight() ? TextAlign.Start : TextAlign.End)
                      .maxLines(1).wordBreak(WordBreak.BREAK_ALL).layoutWeight(1).padding(standardSpacing * 0.5);

                    // Web state saving / history punching indicator
                    if (item.item.wsBackupReqTmId != undefined || item.item.saveHistoryTimeoutId != undefined) {
                      MooSymbolButtonSmall($r('sys.symbol.cup'), () => {
                        animateToImmediately(defaultAnimation(), () => {
                          this.myUi.myTabs.closeTab(item.index);
                        });
                      }, undefined, 6);
                    } else {
                      // Close
                      MooSymbolButtonSmall($r('sys.symbol.xmark'), () => {
                        animateToImmediately(defaultAnimation(), () => {
                          this.myUi.myTabs.closeTab(item.index);
                        });
                      }, undefined, 6);
                    }
                  }
                  .direction(sideareaShouldBeOnTheRight() ? Direction.Ltr : Direction.Rtl)
                  .opacity(item.item.isActive ? 1 : 0.5)
                  .hoverEffect(HoverEffect.Highlight)
                  .padding(standardSpacing * 0.5)
                  .backgroundColor(useEffects() ? getColor(meowThemeColorType.PRIMARY) : getColor(meowThemeColorType.SECONDARY))
                  .border(this.myUi.myTabs.currentTab == item.item
                    ? { width: 2, color: getColor(meowThemeColorType.FONT), radius: defaultInnerRadius }
                    : { width: useEffects() ? 1 : 0, color: $r('sys.color.icon_fourth'), radius: defaultInnerRadius })
                  .onClick(() => {
                    // SLEEP
                    if (this.myUi.tabsSelectingSleep) {
                      this.myUi.myTabs.requestSleep(item.index);
                      return;
                    }
                    // SWITCH
                    animateToImmediately(defaultAnimation(), () => {
                      this.myUi.myTabs.switchTo(item.index);
                      // For slim (phone) views
                      if (!this.myUi.myLayout.wideMode) {
                        if (sideAreaShrinkAuto()) {
                          this.myUi.sideAreaShrinkExpect = true; // Auto shrink.
                        } else {
                          this.myUi.showTabs = false; // Auto close.
                        }
                      }
                    });
                  });
                }
                .draggable(!item.item.restoringWebState)
                .onDragStart((event) => {
                  this.myUi.startDragFromSideArea();
                  const unifiedData = this.myUi.myTabs.dropTabIntoMyAppTunnel(item.item);
                  event.setData(unifiedData);
                })
                .onDragEnd(() => {
                  this.myUi.myTabs.sendFinish();
                });
              })
              .key((item) => item.webStateId);
          }
          .direction(sideareaShouldBeOnTheRight() ? Direction.Rtl : Direction.Ltr)
          .borderRadius(defaultInnerRadius)
          .width('100%')
          .height('auto');
        }
        .justifyContent(FlexAlign.End)
        .alignItems(sideareaShouldBeOnTheRight() ? HorizontalAlign.Start : HorizontalAlign.End)
        .width(this.verticalTabsWidth)
        .layoutWeight(1);

        Row() {
          // Shrink button
          if (sideAreaShrinkButton() && titleBarPositionBottom()) {
            shrinkButton(this.myUi);
          }
          // Sleep
          if (!this.myUi.sideAreaShrunkSummarized) {
            MooSymbolButton({
              icon: $r('sys.symbol.moon_z'),
              onHold: this.myUi.tabsSelectingSleep,
              clickAction: () => {
                // Enter sleep select mode.
                this.myUi.tabsSelectingSleep = !this.myUi.tabsSelectingSleep;
              }
            });
          }
          // New tab
          MooSymbolButton({
            icon: $r('sys.symbol.plus_square'),
            clickAction: () => {
              animateToImmediately(defaultAnimation(), () => {
                this.myUi.myTabs.newTabWrapped();
                if (!this.myUi.myLayout.wideMode) {
                  this.myUi.sideAreaShrinkExpect = true;
                }
                this.listController.scrollToIndex(this.myUi.myTabs.tabs.length - 1);
              });
            }
          });
        }
        .width('100%')
        .justifyContent(sideareaShouldBeOnTheRight() ? FlexAlign.End : FlexAlign.Start);
      }
      .clip(true)
      .alignItems(sideareaShouldBeOnTheRight() ? HorizontalAlign.Start : HorizontalAlign.End)
      .height('100%')
      .width(this.myUi.sideAreaShrunkSummarized ? defaultTabsVerticalShrunkWidth : this.verticalTabsWidth)
      .opacity(this.myUi.tabBarDragHover ? 0.5 : 1)
      .onDragEnter(() => {
        this.myUi.dragAreaEnter(meowDragArea.VERTICAL_TABS);
      })
      .onDragMove(() => {
        this.myUi.dragAreaMove(meowDragArea.VERTICAL_TABS);
      })
      .onDragLeave(() => {
        this.myUi.dragAreaLeave(meowDragArea.VERTICAL_TABS);
      })
      .onDrop((event) => {
        this.myUi.dragAreaDrop(meowDragArea.VERTICAL_TABS);
        const adopted = this.myUi.myTabs.receiveTabFromDragEvent(event);
        event.setResult(adopted ? DragResult.DRAG_SUCCESSFUL : DragResult.DRAG_FAILED);
      });
      if (this.myUi.tabBarDragHover) {
        Text($r('app.string.ScratchingBoard_drop_tab')).attributeModifier(new MooTextModifier(mooTextType.TITLE))
          .width('100%').height('100%').maxLines(1).padding(standardSpacing)
          .textAlign(TextAlign.Center).textVerticalAlign(TextVerticalAlign.CENTER)
          .hitTestBehavior(HitTestMode.Transparent);
      }
    }
    .clip(true)
    .height('100%')
    .width(this.myUi.sideAreaShrunkSummarized ? defaultTabsVerticalShrunkWidth : this.verticalTabsWidth);
  }

  /**
   * The width of the vertical tab.
   */
  get verticalTabsWidth() {
    return this.myUi.myLayout.wideMode ? defaultTabsVerticalWidth : Math.round((this.myUi.myLayout.width - 2 * standardSpacing) * 0.9);
  }
}

export { MeowTabsVertical };
