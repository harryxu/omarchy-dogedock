pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons as Commons
import qs.Ui

Toggle {
  required property var trash

  label: qsTr("Confirm before emptying Trash")
  checked: trash.confirmEmpty
  enabled: trash.confirmationSettingsReady && !trash.savingConfirmation
  foreground: Commons.Color.popups.text
  Accessible.role: Accessible.CheckBox
  Accessible.name: label
  Accessible.checkable: true
  Accessible.checked: checked
  Accessible.onPressAction: if (enabled) clicked()
  onClicked: if (enabled) trash.saveConfirmEmpty(!checked)
}
