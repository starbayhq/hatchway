import QtQuick
import qs.Commons
import "../core/ScriptCommands.js" as ScriptCommands

// The top of the card: the way back, the search field, the selected command's
// argument pills and the view's filter button.
Item {
  id: header

  required property var session

  Component.onCompleted: {
    header.session.queryField = queryInput
    header.session.pillField = function(index) { var pill = pillRepeater.itemAt(index); return pill ? pill.field : null }
  }

  Item {
    id: lead
    width: Look.px(28)
    height: Look.px(28)
    anchors.left: parent.left
    anchors.leftMargin: Look.px(18)
    anchors.verticalCenter: parent.verticalCenter

    Logo {
      anchors.centerIn: parent
      visible: header.session.atRoot
      size: Look.px(22)
    }

    Label {
      anchors.centerIn: parent
      visible: !header.session.atRoot
      text: "\uf060"   // nf-fa-arrow_left
      font.pixelSize: Look.px(15)
      opacity: 0.7
    }

    MouseArea {
      anchors.fill: parent
      enabled: !header.session.atRoot
      cursorShape: Qt.PointingHandCursor
      onClicked: if (!header.session.dismissPopup()) header.session.pop()
    }
  }

  // Room left of the filter button; argument pills sit right after the
  // typed text.
  readonly property real queryRoom: (filterButton.visible ? filterButton.x - Look.px(12) : header.width - Look.px(20)) - queryInput.x

  // What every text field up here shares.
  component Field: LineInput {
    keyFilter: header.session.handleKey
    locked: header.session.blocked
    onTooLong: header.session.showToast("failure", "Too long for this field (limit " + limit + ")")
    caretKeys: header.session.general.navigationBindings
    color: Look.foreground
    caretColor: Look.accent
    caretWidth: Math.max(1, Style.space(2))
    font.family: Look.fontFamily
  }

  Field {
    id: queryInput
    objectName: "queryInput"
    focus: true
    x: lead.x + lead.width + Look.px(12)
    // The whole header takes the click, not just the line of text.
    height: parent.height
    // As wide as its text beside the pills. A header too narrow for both
    // keeps some of each in view.
    width: !pillStrip.visible ? header.queryRoom
      : Math.min(queryInput.fittedWidth, Math.max(header.queryRoom * 0.4, header.queryRoom - pills.width - Look.px(10)))
    value: header.session.query
    requireWhole: true
    onEdited: function(text) { header.session.setQuery(text) }
    onPressed: {
      header.session.interrupt()
      header.session.argFocus = -1
      header.session.focusField()
    }
    onKeyReleased: function(key) { if (key === Qt.Key_Control) header.session.hideNumbers() }
    active: header.session.argFocus < 0 && !header.session.panelOpen && !header.session.blocked
    allowSpaces: !header.session.spec.oneWord
    placeholder: pillStrip.visible ? "" : header.session.spec.placeholder
    Accessible.name: header.session.spec.placeholder || "Search"
    font.pixelSize: Math.round(Style.font.heading * 1.15 * Look.zoom)
  }

  // Scrolls to the pill being typed in when they don't all fit.
  Item {
    id: pillStrip
    visible: header.session.argDefs.length > 0 && !header.session.prompt
    x: queryInput.x + (header.session.query ? queryInput.width : 0) + Look.px(10)
    width: Math.min(pills.width, header.queryRoom - (pillStrip.x - queryInput.x))
    height: parent.height
    clip: pills.width > pillStrip.width

    Row {
      id: pills
      readonly property Item current: header.session.argFocus >= 0 ? pillRepeater.itemAt(header.session.argFocus) : null
      x: pills.current ? -Math.min(pills.current.x, Math.max(0, pills.current.x + pills.current.width - pillStrip.width)) : 0
      anchors.verticalCenter: parent.verticalCenter
      spacing: Look.px(6)

      Repeater {
        id: pillRepeater
        model: pillStrip.visible ? header.session.argDefs : []

        Rectangle {
          id: pill
          required property var modelData
          required property int index
          readonly property string value: header.session.argValues[modelData.name] || ""
          readonly property bool focused: header.session.argFocus === index
          readonly property bool dropdown: modelData.type === "dropdown"
          property alias field: pillInput
          // Steps in with ‹ › around a dropdown's option while it has focus.
          function framed(text) { return pill.dropdown && pill.focused && text ? "‹ " + text + " ›" : text }

          height: Look.px(28)
          width: pillInput.width + Look.px(20)
          radius: Style.cornerRadius
          color: Util.alpha(Look.foreground, pill.focused ? 0.12 : 0.06)
          border.width: 1
          border.color: pill.focused ? Look.accent : Util.alpha(Look.foreground, 0.15)

          function press() {
            if (header.session.dismissPopup()) return
            if (pill.dropdown && pill.focused) header.session.cycleArgument(pill.modelData, 1)
            header.session.interrupt()
            header.session.argFocus = pill.index
            header.session.focusField()
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: pill.dropdown ? Qt.PointingHandCursor : Qt.IBeamCursor
            onPressed: pill.press()
          }

          Field {
            id: pillInput
            objectName: "argumentInput"
            x: Look.px(10)
            height: parent.height
            // The strip has at least 60% of the room beside the filter button.
            width: Math.min(Look.px(200), header.queryRoom * 0.6 - Look.px(30), pillInput.fittedWidth)
            readOnly: pill.dropdown
            requireWhole: !pill.dropdown
            value: pill.dropdown ? pill.framed(ScriptCommands.optionTitle(pill.modelData, pill.value)) : pill.value
            onEdited: function(text) { header.session.setArgument(pill.modelData.name, text) }
            onPressed: pill.press()
            echoMode: pill.modelData.type === "password" ? TextInput.Password : TextInput.Normal
            passwordCharacter: "•"
            opacity: dots.visible ? 0 : 1
            active: pill.focused && !header.session.panelOpen && !header.session.blocked
            placeholder: pill.framed(pill.modelData.placeholder + (pill.modelData.required ? "" : " (optional)"))
            placeholderOpacity: 0.5
            font.pixelSize: Math.round(Style.font.body * Look.zoom)
          }

          // Qt doesn't mask what an input method is still composing, so this
          // stands in for a password field meanwhile.
          Field {
            id: dots
            anchors.fill: pillInput
            enabled: false
            visible: pillInput.echoMode === TextInput.Password && pillInput.preeditText !== ""
            value: dots.visible ? "•".repeat(pillInput.length + pillInput.preeditText.length) : ""
            onTextChanged: dots.cursorPosition = pillInput.cursorPosition + pillInput.preeditText.length
            active: pillInput.active
            cursorVisible: true   // or Qt never creates the caret
            font.pixelSize: pillInput.font.pixelSize
          }
        }
      }
    }
  }

  Rectangle {
    id: filterButton
    objectName: "filterButton"
    visible: !!header.session.filters && !header.session.compact
    anchors.right: parent.right
    anchors.rightMargin: Look.px(16)
    anchors.verticalCenter: parent.verticalCenter
    height: Look.px(28)
    width: filterRow.implicitWidth + Look.px(20)
    radius: Style.cornerRadius
    color: Util.alpha(Look.foreground, header.session.popup === "filter" ? 0.12 : 0.06)
    border.width: 1
    border.color: Util.alpha(Look.foreground, 0.12)

    Row {
      id: filterRow
      anchors.centerIn: parent
      spacing: Look.px(6)

      Label {
        anchors.verticalCenter: parent.verticalCenter
        text: header.session.filterTitle
        opacity: header.session.filter === "all" ? 0.7 : 1
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "▾"
        color: Look.foreground
        opacity: 0.6
        font.pixelSize: Math.round(Style.font.bodySmall * Look.zoom)
      }
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: header.session.clickPopup("filter")
    }
  }

  Rectangle {
    anchors.bottom: parent.bottom
    width: parent.width
    height: Style.spacing.hairline
    color: Util.alpha(Look.foreground, 0.12)
    visible: !header.session.compact
  }
}
