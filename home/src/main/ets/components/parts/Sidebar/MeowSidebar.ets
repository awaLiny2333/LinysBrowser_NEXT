import { AppStorageV2 } from "@kit.ArkUI";
import lazy { webview } from "@kit.ArkWeb";
import { meow, meowLevel } from "../../../catstypicalframework/utils/catsLogger";
import { defaultInnerRadius } from "../../../catstypicalframework/utils/ui";
import { domainOf, unifyDestination } from "../../../catstypicalframework/utils/url";
import { userNewTabUrl } from "../../../hosts/app/tabs/settings";
import { meowDragArea, meowUiHost } from "../../../hosts/system/windows/classes/meowUiHost";
import { meowHistorian } from "../../../hosts/userdata/history/classes/meowHistorian";
import { MooSoloWeb } from "../../common/MooSoloWeb";
import lazy { MooSymbolButton } from "../../common/MooSymbolButton";
import lazy { MooTextButton } from "../../common/MooTextButton";
import lazy { MooTextInputV2 } from "../../common/MooTextInputV2";
import lazy { MooTextModifier } from "../../common/MooTextModifier";
import lazy { SlotEditButton, symbolIconOptions } from "../../common/SlotEditButton";
import { defaultMooSymbolSize, defaultSidebarShrunkWidth, defaultSidebarWidth, getButtonIcon, meowThemeColorType, sidebarContentIconArray, sidebarContentIconSet, standardSpacing, UnifiedButtonsType } from "../../constants";
import { defaultAnimation, getColor, getMySettings, isPreferRightHand, sideareaShouldBeOnTheRight, sideAreaShrinkButton, sidebarButtons, titleBarPositionBottom, useEffects } from "../../settings";
import lazy { MeowBookmarksPanel } from "../Bookmarks/Panel";
import lazy { DownloadsPanel } from "../Downloads/Panel";
import lazy { HistoryPanel } from "../History/Panel";
import lazy { ScratchingBoardPanel } from "../ScratchingBoard/Panel";
import lazy { shrinkButton } from "./SidebarShrinkButton";

@ComponentV2
struct MeowSidebar {
  @Param @Require myUi: meowUiHost;
  @Local myMeowHistorian: meowHistorian = AppStorageV2.connect<meowHistorian>(meowHistorian)!;
  // Local
  @Local showAdd: boolean = false;
  @Local isEditing: boolean = false;
  @Local theList: [string, string][] = sidebarButtons(); // theList would get directly the address, so all modifications are 通透的!
  // Render
  @Local render: boolean = false;
  // Web
  @Param @Once controllerMeow: webview.WebviewController = new webview.WebviewController();

  build() {
    Column({ space: standardSpacing }) {
      if (this.showShrinkButton && !titleBarPositionBottom()) {
        shrinkButton(this.myUi);
      }
      // The panels
      if (this.render) {
        // Look how well they are aligned! Bravo! ヽ（´ー｀）┌
        Column() {
          if (this.myUi.sidebarPage == UnifiedButtonsType.SCRATCHING_BOARD) {
            ScratchingBoardPanel({ myUi: this.myUi, needPadding: false });
          } else if (this.myUi.sidebarPage == UnifiedButtonsType.DOWNLOADS) {
            DownloadsPanel({
              needPadding: false,
              onDropMe: () => {
                this.handleSideAreaDrop();
              },
              onDragEnterMe: () => {
                this.myUi.dragAreaEnter(meowDragArea.PLAIN_SIDEAREA_INSIDE);
              },
              onDragLeaveMe: () => {
                this.myUi.dragAreaLeave(meowDragArea.PLAIN_SIDEAREA_INSIDE);
              }
            });
          } else if (this.myUi.sidebarPage == UnifiedButtonsType.HISTORIES) {
            // History
            if (this.myMeowHistorian.initialized) {
              HistoryPanel({
                myUi: this.myUi, allowEdit: false, needPadding: false, lite: true, autoFocus: false,
                requestVisit: (url) => {
                  this.genericRequestVisit(url);
                },
                onDropMe: () => {
                  this.handleSideAreaDrop();
                },
                onDragEnterMe: () => {
                  this.myUi.dragAreaEnter(meowDragArea.PLAIN_SIDEAREA_INSIDE);
                },
                onDragLeaveMe: () => {
                  this.myUi.dragAreaLeave(meowDragArea.PLAIN_SIDEAREA_INSIDE);
                }
              });
            }
          } else if (this.myUi.sidebarPage == UnifiedButtonsType.BOOKMARKS) {
            // Bookmarks
            MeowBookmarksPanel({
              myUi: this.myUi, needPadding: false, panelWidth: this.sidebarWidth,
              inSidebar: true,
              requestVisit: (url) => {
                this.genericRequestVisit(url);
              }
            });
          }

          // Custom Web
          MooSoloWeb({
            myUi: this.myUi,
            inSideArea: true,
            controllerMeow: this.controllerMeow,
            url: this.myUi.sidebarPage,
            autoLoadUrlOnControllerAttached: !sidebarContentIconSet.has(this.myUi.sidebarPage),
            radius: useEffects() ? defaultInnerRadius : 0,
            onDropMe: () => {
              this.handleSideAreaDrop();
            }
          })
            .visibility(!sidebarContentIconSet.has(this.myUi.sidebarPage) ? Visibility.Visible : Visibility.None);
        }
        .justifyContent(FlexAlign.End)
        .enabled(!this.isEditing)
        .opacity(this.isEditing ? 0.5 : 1)
        .layoutWeight(1)
        .width(this.sidebarWidth);

        this.buttonRow();
      }
    }
    .onAppear(() => {
      setTimeout(() => {
        animateToImmediately(defaultAnimation(), () => {
          this.render = true;
        });
      }, 100);
    })
    .alignItems(sideareaShouldBeOnTheRight() ? HorizontalAlign.Start : HorizontalAlign.End)
    .width(this.myUi.sideAreaShrunkSummarized ? defaultSidebarShrunkWidth : this.sidebarWidth)
    .height('100%');
  }

  /**
   * Any drop inside the sidebar (search inputs, bookmark columns, custom web)
   * finishes the drag and keeps the side area expanded.
   */
  handleSideAreaDrop() {
    this.myUi.dragAreaDrop(meowDragArea.SIDE_AREA);
  }

  genericRequestVisit(url: string) {
    this.myUi.openNewTab(url);
  }

  /**
   * The width of the sidebar.
   */
  get sidebarWidth() {
    return this.myUi.myLayout.wideMode ? defaultSidebarWidth : Math.round((this.myUi.myLayout.width - 2 * standardSpacing) * 0.9);
  }

  /**
   * Button list content.
   */
  @Builder
  buttonRow() {
    List() {
      // Shrink button
      if (this.showShrinkButton && titleBarPositionBottom()) {
        ListItem() {
          shrinkButton(this.myUi);
        };
      }

      Repeat(this.theList)
        .each((item: RepeatItem<string[]>) => {
          ListItem() {
            SlotEditButton({
              type: item.item[1],
              extraParam: item.item[1],
              extraIcon: item.item[0],
              isEditing: this.isEditing,
              hasParam: !sidebarContentIconSet.has(item.item[1]),
              myOnHold: () => {
                return this.myUi.sidebarPage == item.item[1];
              },
              editParamSubmit: (result) => {
                this.theList[item.index][1] = unifyDestination(result, false).url;
                getMySettings().requestSaveToDisk();
              },
              clickAction: () => {
                // Switch
                const newPage = item.item[1];
                animateToImmediately(defaultAnimation(), () => {
                  this.myUi.sidebarPage = newPage;
                });
                getMySettings().setByIndex(83, this.myUi.sidebarPage);

                // Web
                let oldPage = '';
                try {
                  oldPage = this.controllerMeow.getUrl();
                } catch (e) {
                  meow(`this.controllerMeow.getUrl() failed: ${e}`, 'MeowSidebar', meowLevel.ERROR);
                  return;
                }
                if (!sidebarContentIconSet.has(newPage) && (domainOf(oldPage) != domainOf(newPage))) {
                  // New page is a web, and domain has changed.
                  try {
                    meow(`oldPage: ${oldPage}, newPage: ${newPage}, domainOf(oldPage): ${domainOf(oldPage)}, domainOf(newPage): ${domainOf(newPage)}`, 'MeowSidebar', meowLevel.INFO);
                    this.controllerMeow.loadUrl(newPage || userNewTabUrl());
                  } catch (e) {
                    meow(`this.controllerMeow.loadUrl(this.myUi.sidebarPage || userNewTabUrl()); failed: ${e}`, 'MeowSidebar', meowLevel.ERROR);
                  }
                }
              },
              requestDelete: () => {
                animateToImmediately(defaultAnimation(), () => {
                  this.theList.splice(item.index, 1);
                });
                getMySettings().requestSaveToDisk();
              },
              aboutToShowMenu: () => {
                this.myUi.sideAreaShrinkBlock_menu = true;
              },
              didHideMenu: () => {
                this.myUi.sideAreaShrinkExpect = false;
                this.myUi.sideAreaShrinkBlock_menu = false;
              },
              menuExtra: sidebarContentIconSet.has(item.item[1]) ? undefined : () => {
                this.iconSelect(item);
              }
            });
          };
        })
        .onMove((from: number, to: number) => {
          // Move
          const item = this.theList[from];
          this.theList.splice(from, 1);
          this.theList.splice(to, 0, item);
          getMySettings().requestSaveToDisk();
        });

      // Add button
      if (this.isEditing) {
        ListItem() {
          MooTextButton({
            text: $r('app.string.General_new'),
            clickAction: () => {
              this.showAdd = !this.showAdd;
            }
          })
            .opacity(0.75)
            .bindContextMenu(this.showAdd, this.addMenuBuilder(), {
              aboutToAppear: () => {
                this.myUi.sideAreaShrinkBlock_menu = true;
              },
              onDidDisappear: () => {
                this.myUi.sideAreaShrinkExpect = false;
                this.myUi.sideAreaShrinkBlock_menu = false;
                this.showAdd = false;
              },
              backgroundColor: useEffects() ? Color.Transparent : getColor(meowThemeColorType.PRIMARY),
              backgroundBlurStyle: useEffects() ? BlurStyle.COMPONENT_ULTRA_THICK : BlurStyle.NONE,
            });
        };
      } else {
        ListItem() {
          Text('|').attributeModifier(new MooTextModifier()).height(defaultMooSymbolSize).opacity(0.5).padding({ left: standardSpacing * 0.7, right: standardSpacing * 0.7 }); // Spacing
        };
      }

      // Edit toggle button
      ListItem() {
        MooSymbolButton({
          icon: this.isEditing ? $r('sys.symbol.square_and_pencil_fill') : $r('sys.symbol.square_and_pencil'),
          onHold: this.isEditing,
          clickAction: () => {
            animateToImmediately(defaultAnimation(), () => {
              this.isEditing = !this.isEditing;
            });
          }
        });
      };
    }
    .direction(isPreferRightHand() ? Direction.Ltr : Direction.Rtl)
    .scrollBar(BarState.Off)
    .listDirection(Axis.Horizontal)
    .height(defaultMooSymbolSize)
    .clip(true)
    .width(this.sidebarWidth);
  }

  /**
   * To show shrink button or not.
   */
  get showShrinkButton() {
    return sideAreaShrinkButton() && !this.myUi.showingVerticalTabs;
  }

  /**
   * The menu content used to add new sidebar button.
   */
  @Builder
  addMenuBuilder() {
    List() {
      Repeat(sidebarContentIconArray)
        .each((obj: RepeatItem<string>) => {
          ListItem() {
            MooSymbolButton({
              icon: getButtonIcon(obj.item, $r('sys.symbol.link')), clickAction: () => {
                animateToImmediately(defaultAnimation(), () => {
                  this.theList.push(['', obj.item]);
                });
                getMySettings().requestSaveToDisk();
              }
            });
          };
        });
      ListItem() {
        MooSymbolButton({
          icon: $r('sys.symbol.link'), clickAction: () => {
            animateToImmediately(defaultAnimation(), () => {
              this.theList.push(['link', '']);
            });
            getMySettings().requestSaveToDisk();
          }
        });
      };
    }
    .scrollBar(BarState.Off)
    .listDirection(Axis.Horizontal)
    .width('auto')
    .height('auto');
  }

  /**
   * The panel to select a sidebar button.
   * @param item The item of the button string.
   */
  @Builder
  iconSelect(item: RepeatItem<string[]>) {
    // Icon select
    Flex({ wrap: FlexWrap.Wrap }) {
      Repeat(symbolIconOptions)
        .each((icon) => {
          MooSymbolButton({
            icon: $r('sys.symbol.'.concat(icon.item)),
            clickAction: () => {
              animateToImmediately(defaultAnimation(), () => {
                item.item[0] = icon.item;
              });
              // Will trigger the change event in the text input, so we don't need to request for a save here.
              // getMySettings().requestSaveToDisk();
            }
          });
        });
    }
    .constraintSize({ maxWidth: 10 * defaultMooSymbolSize + standardSpacing + (useEffects() ? 2 : 0) })
    .padding(standardSpacing * 0.5)
    .backgroundColor(getColor(meowThemeColorType.SECONDARY))
    .border({ radius: defaultInnerRadius, width: useEffects() ? 1 : 0, color: $r('sys.color.icon_fourth') });

    // Other id
    MooTextInputV2({
      text: item.item[0],
      icon: $r('sys.symbol.rename'),
      placeholder: '󰊄',
      autoLength: true,
      onChange: (value) => {
        if (item.item[0] != value) {
          animateToImmediately(defaultAnimation(), () => {
            item.item[0] = value;
          });
        }
        getMySettings().requestSaveToDisk();
      },
      onDropMe: () => {
        this.handleSideAreaDrop();
      },
      onDragEnterMe: () => {
        this.myUi.dragAreaEnter(meowDragArea.PLAIN_SIDEAREA_INSIDE);
      },
      onDragLeaveMe: () => {
        this.myUi.dragAreaLeave(meowDragArea.PLAIN_SIDEAREA_INSIDE);
      },
    })
      .padding({ left: standardSpacing * 0.5 });
  }
}

export { MeowSidebar };
