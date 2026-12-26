"""Unpack audio.cpp's eSpeak data package into a folder.

usage: unpack-espeak-data.py <package.bin> <folder>

The package is a GGUF file without tensors. Its metadata holds the file names,
the offset where each file starts, and the bytes of all files in one array.
"""

import struct
import sys
from itertools import pairwise
from pathlib import Path

# GGUF's numbers for the value types that the package uses
STRING = 8
ARRAY = 9
NUMBERS = {0: "B", 4: "I", 10: "Q"}


class Reader:
    def __init__(self, data):
        self.data = data
        self.position = 0

    def numbers(self, code, count):
        layout = f"<{count}{code}"
        values = struct.unpack_from(layout, self.data, self.position)
        self.position += struct.calcsize(layout)
        return values

    def number(self, code):
        return self.numbers(code, 1)[0]

    def blob(self, length):
        return self.numbers("s", length)[0]

    def string(self):
        return self.blob(self.number("Q")).decode("utf-8")

    def value(self):
        kind = self.number("I")
        if kind == STRING:
            return self.string()
        if kind != ARRAY:
            return self.number(NUMBERS[kind])
        kind, count = self.number("I"), self.number("Q")
        if kind == STRING:
            return [self.string() for _ in range(count)]
        if NUMBERS[kind] == "B":
            return self.blob(count)
        return self.numbers(NUMBERS[kind], count)


def main():
    package, folder = Path(sys.argv[1]), Path(sys.argv[2])
    reader = Reader(package.read_bytes())
    if reader.blob(4) != b"GGUF":
        raise ValueError("Not a GGUF file")
    reader.number("I")  # format version
    reader.number("Q")  # tensor count
    metadata = {}
    for _ in range(reader.number("Q")):
        key = reader.string()
        metadata[key] = reader.value()

    names = metadata["audiocpp.embedded_files.names"]
    offsets = metadata["audiocpp.embedded_files.offsets"]
    data = metadata["audiocpp.embedded_files.data"]
    if offsets[0] != 0 or offsets[-1] != len(data) or any(start > end for start, end in pairwise(offsets)):
        raise ValueError("The file offsets don't match the data")
    for name, (start, end) in zip(names, pairwise(offsets), strict=True):
        if Path(name).is_absolute() or ".." in Path(name).parts:
            raise ValueError(f"Unsafe file name: {name}")
        path = folder / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data[start:end])


main()
