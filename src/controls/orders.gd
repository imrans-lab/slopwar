class_name Orders
extends RefCounted
## What a player is asking their ship to do right now.

var turn := 0.0  ## -1 is full counter-clockwise, 1 is full clockwise.
var thrust := false
var torpedo_presses := 0
var torpedo_held := false
var beam := false
var hyperspace := false
var transfer := 0  ## 1 moves energy into the shield, -1 moves shield into energy.
var manual_transfer := false  ## Holding both transfer controls is also a manual choice.
var assisted_torpedo := false
var assisted_beam := false
