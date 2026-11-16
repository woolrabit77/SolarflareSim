extends RefCounted
## Atomic file output: everything is written to a temporary sibling first and renamed
## over the target only after a complete, flushed write. A failure leaves the previous
## file untouched and removes the temporary file. All functions return {path, bytes}
## or {error: Korean message}; they never raise.
const TEMP_TAG := ".tmp-write"

## Temporary sibling of `path`. The extension is kept (image savers choose the format by it).
static func temp_path(path: String) -> String:
	return path.get_basename() + TEMP_TAG + "." + path.get_extension() if not path.get_extension().is_empty() else path + TEMP_TAG

## `writer` is called with the temporary path and returns "" or an error message.
static func write_with(path: String, writer: Callable) -> Dictionary:
	if path.is_empty(): return {"error": "저장 경로가 비어 있습니다."}
	var dir := path.get_base_dir()
	if not dir.is_empty() and not DirAccess.dir_exists_absolute(dir): return {"error": "폴더가 없습니다: " + dir}
	var temp := temp_path(path)
	var failure: String = str(writer.call(temp))
	if failure.is_empty() and not FileAccess.file_exists(temp): failure = "임시 파일이 만들어지지 않았습니다: " + path
	if not failure.is_empty():
		DirAccess.remove_absolute(temp)
		return {"error": failure}
	var rename_error := DirAccess.rename_absolute(temp, path)
	if rename_error != OK:
		DirAccess.remove_absolute(temp)
		return {"error": "파일을 저장할 수 없습니다(%s): %s" % [error_string(rename_error), path]}
	return {"path": path, "bytes": FileAccess.get_file_as_bytes(path).size() if FileAccess.file_exists(path) else 0}

static func write_text(path: String, text: String) -> Dictionary:
	return write_with(path, func(temp: String) -> String:
		var file := FileAccess.open(temp, FileAccess.WRITE)
		if file == null: return "파일을 쓸 수 없습니다(%s): %s" % [error_string(FileAccess.get_open_error()), path]
		file.store_string(text)
		file.flush()
		var status := file.get_error()
		file.close()
		return "" if status == OK else "쓰기 실패(%s): %s" % [error_string(status), path])

## Removes leftover temporary files next to `path` (after a crash); returns how many were removed.
static func clean_stale(path: String) -> int:
	var temp := temp_path(path)
	if FileAccess.file_exists(temp):
		DirAccess.remove_absolute(temp)
		return 1
	return 0
