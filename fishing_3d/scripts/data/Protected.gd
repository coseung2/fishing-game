extends RefCounted
## Kinds that may not be kept in Korea: endangered (class II) or a natural
## monument. One that bites is met, logged and let go; the ones an angler kept
## before this rule stay where they are.
const KINDS := ["yeolmogeo", "eoreumchi", "dolsangeo", "ganeundolgogi"]


static func is_kind(row: Dictionary) -> bool:
	return str(row.get("species_id", "")) in KINDS
