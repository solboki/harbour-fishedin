// The standard Sailfish glowing dot that marks something new, as in the
// Messages application, in the highlight colour of the current ambience.
import QtQuick 2.6
import Sailfish.Silica 1.0

GlassItem {
    color: Theme.highlightColor
    falloffRadius: 0.16
    radius: 0.15
    cache: false
}
