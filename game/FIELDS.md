# FIELDS.md: every field in t_state

> STATE-4: every field in `core/state/` has a row here, added in the same
> change. Sections in tick order.

## Memory (MEM-1, MEM-3)
| Part | Size | Holds |
|---|---|---|
| `t_state` | `sizeof(t_state)` | all game state |
| `arena_data` | | the data tables, read-only after init |
| `arena_tick` | | scratch memory, reset every tick |

## Capacities (MEM-6)
| Name | Value | Why this size |
|---|---|---|
| `ENTITY_CAP` | | |

## core (writers: core.c, tick.c)
| Field | Type | Unit | Readers | Meaning |
|---|---|---|---|---|
| `core.tick` | `uint64_t` | ticks | all | ticks run since the start |
| `core.dt_s` | `double` | s | all | seconds per tick (1 / UPS) |
| `core.seed` | `uint64_t` | - | inits | the game seed |
| `core.arena_data` | `t_arena` | - | data | see Memory |
| `core.arena_tick` | `t_arena` | - | all, during a tick | see Memory |

## life (writer: life)
Layout: struct of arrays, because most loops only read `alive`.

| Field | Type | Unit | Readers | Meaning |
|---|---|---|---|---|
| `life.alive[ENTITY_CAP]` | `uint8_t` | - | all | 1 if the slot is alive |
| `life.gen[ENTITY_CAP]` | `uint32_t` | - | `life_read` | goes up by one when the slot is freed |

Queues:
| Queue | Item | Cap | Emptied by | Readers | When full |
|---|---|---|---|---|---|
| `life.spawned` | slot + request data | | `life_update` | every system with per-slot data | |
| `life.despawned` | slot | | `life_update` | every system with per-slot data | |

## <section> (writer: <system>)
Layout: struct of arrays | array of structs, because ...

| Field | Type | Unit | Readers | Meaning |
|---|---|---|---|---|
| | | | | |

Queues:
| Queue | Item | Cap | Emptied by | Readers | When full |
|---|---|---|---|---|---|
| | | | | | |

Invariants (STATE-10):
-
