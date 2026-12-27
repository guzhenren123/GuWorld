extends RefCounted

const MAX_BYTES := 16 * 1024 * 1024

static func write(run, path := "user://run.v1") -> bool:
	return write_data(run.snapshot(),path)

static func write_data(data: Dictionary, path: String) -> bool:
	var bytes := var_to_bytes(data)
	if bytes.is_empty() or bytes.size() > MAX_BYTES:
		return false
	var tmp_path := path + ".tmp"
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_32(bytes.size())
	file.store_buffer(bytes)
	file.flush()
	var ok := file.get_error() == OK and file.get_length() == bytes.size() + 4
	file.close()
	if not ok or DirAccess.rename_absolute(tmp_path, path) != OK:
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(tmp_path)
		return false
	return true

static func read_data(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() < 8 or file.get_length() > MAX_BYTES + 4:
		return null
	var size := file.get_32()
	if size != file.get_length() - 4:
		return null
	return bytes_to_var(file.get_buffer(size))

static func read(run, path := "user://run.v1") -> bool:
	return run.restore(read_data(path))
