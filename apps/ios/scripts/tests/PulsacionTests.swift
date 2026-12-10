import Foundation

// Mantener pulsada una fila de canción sólo abre el menú, nunca la reproduce (DECISIONS 121): Pulsacion.eraLarga.
// Lo mismo que `PulsacionLargaTest` de Android con `Modifier.tactile`.

var fallos = 0, total = 0
func cierto(_ c: Bool, _ que: String) { total += 1; if !c { fallos += 1; print("FALLA: \(que)") } }

let t0 = Date(timeIntervalSince1970: 1_000_000)
func en(_ s: TimeInterval) -> Date { t0.addingTimeInterval(s) }

// Un toque corto: la acción va.
var p = Pulsacion()
p.empieza(en(0)); p.acaba(en(0.12))
cierto(!p.eraLarga(en(0.13)), "un toque de 0,12 s reproduce")

// Mantener pulsado 1,3 s (lo del test de interfaz) y soltar: no reproduce, salga o no el menú.
p.empieza(en(10)); p.acaba(en(11.3))
cierto(p.eraLarga(en(11.31)), "1,3 s pulsada no reproduce")

// La acción antes de que llegue el «soltar» (el orden no está garantizado en SwiftUI): cuenta hasta ahora.
p.empieza(en(20))
cierto(p.eraLarga(en(21.3)), "1,3 s pulsada, sin el «soltar» todavía, no reproduce")
p.empieza(en(30))
cierto(!p.eraLarga(en(30.1)), "0,1 s pulsada, sin el «soltar» todavía, reproduce")

// Justo en el límite: 0,5 s ya es larga.
p.empieza(en(40)); p.acaba(en(40 + Pulsacion.larga))
cierto(p.eraLarga(en(40.6)), "0,5 s ya es una pulsación larga")
p.empieza(en(50)); p.acaba(en(50.49))
cierto(!p.eraLarga(en(50.5)), "0,49 s todavía es un toque")

// Sin pulsación (VoiceOver, Control por botón): la acción va.
var q = Pulsacion()
cierto(!q.eraLarga(en(60)), "sin pulsación reproduce")

// Una pulsación larga que se quedó a medias (se desplazó la lista) no bloquea una acción que llega mucho después.
q.empieza(en(70)); q.acaba(en(72))
cierto(!q.eraLarga(en(80)), "una pulsación vieja no bloquea la acción de VoiceOver")

// Cada pulsación se olvida al usarse: después de una larga, un toque corto reproduce.
q.empieza(en(90)); q.acaba(en(91))
cierto(q.eraLarga(en(91.01)), "larga")
q.empieza(en(92)); q.acaba(en(92.1))
cierto(!q.eraLarga(en(92.11)), "el toque de después reproduce")
cierto(!q.eraLarga(en(92.12)), "una segunda acción sin pulsar reproduce")

// La caja: lo mismo con isPressed de verdad (fechas del reloj).
let caja = CajaPulsacion()
caja.cambia(true); caja.cambia(false)
cierto(!caja.eraLarga(), "la caja: un toque reproduce")

// Enlaces con menú (DECISIONS 122): una carpeta, una portada, una fila de «Tu música» o un fijado.
var a = Apertura<String>()
var e = Pulsacion()
e.empieza(en(100)); e.acaba(en(102))
a.suelta("Carpeta Viajes", &e, en(102.01))
cierto(!a.hayAbierta, "2 s pulsada, la carpeta no se abre al soltar (salga o no el menú)")
e.empieza(en(103)); e.acaba(en(103.6))
a.suelta("Carpeta Viajes", &e, en(103.61))
cierto(a.abierta == nil, "0,6 s pulsada tampoco la abre")
e.empieza(en(110)); e.acaba(en(110.1))
a.suelta("Carpeta Viajes", &e, en(110.11))
cierto(a.abierta == "Carpeta Viajes", "un toque corto la abre")
a.cierra()
cierto(!a.hayAbierta, "volver atrás la cierra")
a.suelta("Favoritos", &e, en(120))
cierto(a.abierta == "Favoritos", "sin pulsación (VoiceOver) abre")
a.cierra()
e.empieza(en(130))
a.suelta("Gimnasio", &e, en(131.2))
cierto(!a.hayAbierta, "la acción antes del «soltar» tras 1,2 s no abre")
let cajaE = CajaPulsacion()
var b = Apertura<Int>()
cajaE.cambia(true); cajaE.cambia(false); cajaE.suelta(7, en: &b)
cierto(b.abierta == 7, "la caja: un toque abre")

// DECISIONS 123: la marca de «pulsación larga» se borra al empezar otra pulsación y caduca sola a los 3 s.
var r = Pulsacion()
// (a) El menú cancela el «pulsado» a los 0,5 s y la acción llega al soltar, a los 2 s: no se hace (CI 48623432347).
r.empieza(en(200)); r.acaba(en(200.5))
cierto(r.eraLarga(en(202)), "(a) cancelada a los 0,5 s y la acción a los 2 s: no se hace")
// (b) Un toque corto normal: se hace.
r.empieza(en(210)); r.acaba(en(210.1))
cierto(!r.eraLarga(en(210.11)), "(b) un toque corto se hace")
// (c) Una pulsación larga (sin acción) y luego un toque corto: el toque se hace.
r.empieza(en(220)); r.acaba(en(222))
r.empieza(en(222.5)); r.acaba(en(222.6))
cierto(!r.eraLarga(en(222.61)), "(c) tras una pulsación larga, el toque corto se hace")
// (d) Una pulsación larga y, 4 s después, una activación sin pulsación (VoiceOver): se hace.
r.empieza(en(230)); r.acaba(en(232))
cierto(!r.eraLarga(en(236)), "(d) VoiceOver 4 s después de una pulsación larga: se hace")
// Al límite: a los 3 s todavía no se hace; pasados, sí.
r.empieza(en(240)); r.acaba(en(241))
cierto(r.eraLarga(en(244)), "a los 3 s justos la marca sigue")
r.empieza(en(250)); r.acaba(en(251))
cierto(!r.eraLarga(en(254.01)), "pasados 3 s la marca ha caducado")

// El registro de los tests: sólo si alguien lo pide (el escenario de los tests), con cada paso.
var lineas: [String] = []
let cajaR = CajaPulsacion()
cajaR.cambia(true); cajaR.cambia(false); _ = cajaR.eraLarga()
cierto(lineas.isEmpty, "sin registrar, no se anota nada")
CajaPulsacion.registrar = { lineas.append($0) }
cajaR.cambia(true); cajaR.cambia(false); _ = cajaR.eraLarga(); _ = cajaR.eraLarga()
CajaPulsacion.registrar = nil
cierto(lineas.count == 4 && lineas[0] == "pulsa" && lineas[1].hasPrefix("suelta tras ") && lineas[2].hasSuffix("se hace")
       && lineas[3] == "acción sin pulsación: se hace", "el registro: \(lineas)")
// La acción llega antes que el soltar (lo que pasó en la CI 48642523396): el soltar dice lo que duró de verdad, no -1.
lineas = []
CajaPulsacion.registrar = { lineas.append($0) }
let cajaS = CajaPulsacion()
cajaS.cambia(true, en: en(300)); _ = cajaS.eraLarga(en: en(308.22)); cajaS.cambia(false, en: en(308.23))
CajaPulsacion.registrar = nil
cierto(lineas == ["pulsa", "acción tras 8.22 s: larga, no se hace", "suelta tras 8.23 s"], "el registro con la acción antes del soltar: \(lineas)")

// Como en Kitchen.swift: `cambia` se pasa tal cual donde se espera (Bool) -> Void (lo que rompió la compilación de 5fa16ce).
let comoAlPulsar: (Bool) -> Void = cajaS.cambia
comoAlPulsar(true); comoAlPulsar(false)
cierto(true, "cambia encaja en (Bool) -> Void")
print("Pulsación: \(total - fallos)/\(total)")
exit(fallos == 0 ? 0 : 1)
