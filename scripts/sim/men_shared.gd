extends RefCounted
## Що модуль native має знати про все поле одразу.

var tick := 0
var bodies := PackedByteArray()       # де лежать полеглі, клітинки 1,5 м: через них переступають
var rocks := PackedVector3Array()    # хати: x, y, радіус
var where := PackedInt32Array()      # по клітинці на кожного бійця бою
