import { defaultInnerRadius } from "../../../catstypicalframework/utils/ui";
import { meowDragArea, meowUiHost } from "../../../hosts/system/windows/classes/meowUiHost";
import { MooSymbolButton } from "../../common/MooSymbolButton";
import { MooSymbolButtonSmall } from "../../common/MooSymbolButtonSmall";
import { MooTextModifier } from "../../common/MooTextModifier";
import { defaultMooSymbolSize, meowThemeColorType, mooTextType, standardComponentHeight, standardSpacing, textInputSlimHeight } from "../../constants";
import { defaultAnimation, getColor, isPreferRightHand, useEffects } from "../../settings";

@ComponentV2
struct MeowTabsHorizontal {
  @Param @Require myUi: meowUiHost;
  // Local
  @Local myWidth: number = this.myUi.myLayout.width;
  mySpacing = standardSpacing * 0.75;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Row({ space: this.mySpacing }) {
        if (this.myUi.myTabs.tabs.length == 0) {
          Text($r('app.string.General_empty')).attributeModifier(new MooTextModifier()).opacity(0.75).padding(standardSpacing * 0.5);
        } else {
          List({ space: this.mySpacing }) {
            Repeat(this.myUi.myTabs.tabs)
              .each((item) => {
                ListItem() {
                  // Tab item
                  Row() {
                    // Show the title, unless is the selected tab in a tight situation
                    if (!(this.tight && this.myUi.myTabs.currentTab == item.item)) {
                      Text(item.item.title || 'Meow').attributeModifier(new MooTextModifier()).maxLines(1).wordBreak(WordBreak.BREAK_ALL).layoutWeight(1).textOverflow({ overflow: TextOverflow.Clip }).padding(standardSpacing * 0.6);
                    }
                    // Show the close button if not in tight button,
                    // Or is the selected tab (even if in a tight situation)
                    if (!this.tight || this.myUi.myTabs.currentTab == item.item) {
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
                  }
                  .opacity(item.item.isActive ? 1 : 0.5)
                  .height(textInputSlimHeight)
                  .justifyContent(isPreferRightHand() ? FlexAlign.End : FlexAlign.Start)
                  .width(this.widthEachTab - this.mySpacing)
                  .hoverEffect(HoverEffect.Highlight)
                  .padding(this.tight ? 1 : standardSpacing * 0.25)
                  .backgroundColor(getColor(meowThemeColorType.PRIMARY))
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
                    });
                  });
                }
                .draggable(!item.item.restoringWebState)
                .onDragStart((event) => {
                  const unifiedData = this.myUi.myTabs.dropTabIntoMyAppTunnel(item.item);
                  event.setData(unifiedData);
                })
                .onDragEnd(() => {
                  this.myUi.myTabs.sendFinish();
                });
              })
              .key((item) => item.webStateId);
          }
          .clip(false)
          .scrollBar(BarState.Off)
          .alignListItem(ListItemAlign.Center)
          .height('100%')
          .width('auto')
          .listDirection(Axis.Horizontal);

          Row(); // Space
        }
        // Buttons
        Row({ space: standardSpacing * 0.25 }) {
          // New tab
          MooSymbolButton({
            icon: $r('sys.symbol.plus_square'),
            clickAction: () => {
              animateToImmediately(defaultAnimation(), () => {
                this.myUi.myTabs.newTabWrapped();
              });
            }
          });
          // Sleep
          MooSymbolButton({
            icon: $r('sys.symbol.moon_z'),
            onHold: this.myUi.tabsSelectingSleep,
            clickAction: () => {
              // Enter sleep select mode.
              this.myUi.tabsSelectingSleep = !this.myUi.tabsSelectingSleep;
            }
          });
        };
      }
      .direction(isPreferRightHand() ? Direction.Ltr : Direction.Rtl)
      .justifyContent(FlexAlign.End)
      .onAreaChange((o, n) => {
        if (o.width != n.width) {
          animateToImmediately(defaultAnimation(), () => {
            this.myWidth = n.width as number;
          });
        }
      })
      .height(textInputSlimHeight)
      .width('100%')
      .opacity(this.myUi.tabBarDragHover ? 0.5 : 1)
      .onDragEnter(() => {
        this.myUi.dragAreaEnter(meowDragArea.HORIZONTAL_TABS);
      })
      .onDragMove(() => {
        this.myUi.dragAreaMove(meowDragArea.HORIZONTAL_TABS);
      })
      .onDragLeave(() => {
        this.myUi.dragAreaLeave(meowDragArea.HORIZONTAL_TABS);
      })
      .onDrop((event) => {
        this.myUi.dragAreaDrop(meowDragArea.HORIZONTAL_TABS);
        const adopted = this.myUi.myTabs.receiveTabFromDragEvent(event);
        event.setResult(adopted ? DragResult.DRAG_SUCCESSFUL : DragResult.DRAG_FAILED);
      });
      if (this.myUi.tabBarDragHover) {
        Text($r('app.string.ScratchingBoard_drop_tab')).attributeModifier(new MooTextModifier(mooTextType.TITLE))
          .width('100%').height('100%').maxLines(1).padding({ left: standardSpacing, right: standardSpacing })
          .textAlign(TextAlign.Center).textVerticalAlign(TextVerticalAlign.CENTER)
          .hitTestBehavior(HitTestMode.Transparent);
      }
    }
    .width('100%')
    .height(textInputSlimHeight);
  }

  @Computed
  get widthEachTab() {
    return (this.myWidth - defaultMooSymbolSize * 2 - this.mySpacing) / this.myUi.myTabs.tabs.length;
  }

  get tight() {
    return this.widthEachTab < standardComponentHeight;
  }
}

export { MeowTabsHorizontal };
