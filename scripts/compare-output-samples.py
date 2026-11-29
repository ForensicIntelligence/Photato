"""Compare matched, interleaved raster samples for the Photoshop output audit."""

import argparse
from contextlib import ExitStack
from hashlib import sha256
import json
import os
from pathlib import Path
import sys


SAMPLE_BYTES = {"u8": 1, "u16": 2, "f32": 4}


def file_stamp(stream):
    item = os.fstat(stream.fileno())
    return item.st_dev, item.st_ino, item.st_size, item.st_mtime_ns, item.st_ctime_ns


def compare(reference, actual, width, height, channels, sample_type,
            reference_before=None, actual_before=None):
    if width < 1 or height < 1 or not 1 <= channels <= 64:
        raise ValueError("Dimensions must be positive and channel count must be between 1 and 64.")
    if (reference_before is None) != (actual_before is None):
        raise ValueError("Provide both unedited inputs to measure the affected region.")
    pixel_size = channels * SAMPLE_BYTES[sample_type]
    pixels = width * height
    byte_count = pixels * pixel_size
    paths = {"reference": reference, "actual": actual}
    if reference_before is not None:
        paths.update(referenceBefore=reference_before, actualBefore=actual_before)

    exact = affected = affected_exact = 0
    hashes = {name: sha256() for name in paths}
    block = max(1, (256 * 1024) // pixel_size)
    with ExitStack() as stack:
        streams = {name: stack.enter_context(path.open("rb")) for name, path in paths.items()}
        stamps = {name: file_stamp(stream) for name, stream in streams.items()}
        for name, stamp in stamps.items():
            if stamp[2] != byte_count:
                raise ValueError(f"{name} has {stamp[2]} bytes. The declared layout requires {byte_count} bytes.")
        for first in range(0, pixels, block):
            count = min(block, pixels - first)
            expected = count * pixel_size
            buffers = {name: stream.read(expected) for name, stream in streams.items()}
            for name, data in buffers.items():
                if len(data) != expected:
                    raise ValueError(f"{name} changed length during comparison.")
                hashes[name].update(data)
            left = buffers["reference"]
            right = buffers["actual"]
            unchanged = reference_before is not None and (
                left == buffers["referenceBefore"] and right == buffers["actualBefore"])
            entire_block_matches = left == right
            if entire_block_matches:
                exact += count
            if reference_before is None:
                affected += count
                if entire_block_matches:
                    affected_exact += count
                    continue
            elif unchanged and entire_block_matches:
                continue

            for at in range(0, expected, pixel_size):
                stop = at + pixel_size
                reference_pixel = left[at:stop]
                actual_pixel = right[at:stop]
                same = entire_block_matches or reference_pixel == actual_pixel
                if not entire_block_matches:
                    exact += same
                if reference_before is None:
                    affected_exact += same
                elif not unchanged:
                    changed = (reference_pixel != buffers["referenceBefore"][at:stop]
                               or actual_pixel != buffers["actualBefore"][at:stop])
                    affected += changed
                    affected_exact += changed and same
        for name, stream in streams.items():
            if file_stamp(stream) != stamps[name] or stream.read(1):
                raise ValueError(f"{name} changed during comparison.")

    return {
        "width": width, "height": height, "channels": channels, "sampleType": sample_type,
        "pixels": pixels, "exactPixels": exact, "affectedPixels": affected,
        "affectedExactPixels": affected_exact,
        "exactPercent": 100 * exact / pixels,
        "affectedExactPercent": 100 * affected_exact / affected if affected else None,
        "meetsOutputFloor": exact * 100 > 99 * pixels and (
            affected == 0 or affected_exact * 100 > 99 * affected),
        "inputSHA256": {name: value.hexdigest() for name, value in hashes.items()},
    }


def main():
    parser = argparse.ArgumentParser(
        description=__doc__,
        epilog="Inputs must use the same colour profile, channel order and byte order. The tool compares stored samples.")
    parser.add_argument("reference", type=Path)
    parser.add_argument("actual", type=Path)
    parser.add_argument("--width", type=int, required=True)
    parser.add_argument("--height", type=int, required=True)
    parser.add_argument("--channels", type=int, required=True)
    parser.add_argument("--sample-type", choices=SAMPLE_BYTES, required=True)
    parser.add_argument("--reference-before", type=Path)
    parser.add_argument("--actual-before", type=Path)
    args = parser.parse_args()
    try:
        receipt = compare(args.reference, args.actual, args.width, args.height, args.channels,
                          args.sample_type, args.reference_before, args.actual_before)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    print(json.dumps(receipt, indent=2))


if __name__ == "__main__":
    sys.exit(main())
