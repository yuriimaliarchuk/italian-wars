extends RefCounted
## Спільні дані для потоків, що рахують бійців (block.run_job). Потоки їх лише читають.
##
## УВАГА: у коді, що виконується в потоках, кожне значення мусить мати тип. Операції над
## безтиповими значеннями Godot кешує просто в коді функції, і цей кеш не захищений від потоків:
## коли два потоки вперше виконують той самий рядок, рушій падає (так було 22.12.2026 на M4).
## Стежить за цим tools/check_threads.py.

var tick := 0
var bodies := PackedByteArray()       # де лежать полеглі, клітинки 1,5 м: через них переступають
# на кожного бійця поруч із ворогом
var pos := PackedVector2Array()
var blk := PackedInt32Array()        # чия це частина (індекс у списку частин)
var ang := PackedFloat32Array()      # куди дивиться
var cav := PackedByteArray()
var duel := PackedInt32Array()       # з ким б'ється (номер бійця) або −1
var cd := PackedFloat32Array()       # за скільки вдарить знову: супротивник бачить замах
var pk := PackedByteArray()          # стан бійця
var mo := PackedByteArray()          # яким ударом замахнувся
var luck := PackedFloat32Array()     # жереб цього удару
var rocks := PackedVector3Array()    # хати: x, y, радіус
var where := PackedInt32Array()      # номер бійця → індекс у цих масивах або −1
var head := PackedFloat32Array()     # куди справді повернутий
var dep := PackedFloat32Array()      # котрий ряд
var vel := PackedVector2Array()
# на кожну частину
var low := PackedFloat32Array()      # наскільки опущені піки
var brace := PackedFloat32Array()    # чи вперті в землю
var tip := PackedFloat32Array()      # як далеко вістря
var kill := PackedFloat32Array()     # шанс смертельного удару в поєдинку
var role := PackedInt32Array()
var order := PackedFloat32Array()
var single := PackedByteArray()
# сітки сусідів
var head0 := PackedInt32Array()      # клітинки 3 м, сторона 0
var head1 := PackedInt32Array()      # клітинки 3 м, сторона 1
var next := PackedInt32Array()
var fhead := PackedInt32Array()      # клітинки 1,5 м, усі разом
var fnext := PackedInt32Array()
