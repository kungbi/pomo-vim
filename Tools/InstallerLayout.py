"""Generate a single-view Finder store for PomoVim's read-only HFS+ installer."""
from pathlib import Path
import plistlib
import stat
from struct import pack, unpack_from
import sys


def u16(raw, offset):
    return unpack_from(">H", raw, offset)[0]


def u32(raw, offset):
    return unpack_from(">I", raw, offset)[0]


def catalog(raw):
    """Read the creation dates and catalog IDs assigned by makehybrid."""
    partition = next(i * 512 for i in range(1, u32(raw, 516) + 1)
                     if raw[i*512 + 48:i*512 + 57] == b'Apple_HFS')
    volume = memoryview(raw)[u32(raw, partition + 8)*512:]
    header = volume[1024:]
    assert header[:2] == b'H+', "Expected HFS+"
    block_size = u32(header, 40)

    def fork(record, offset):
        length, = unpack_from(">Q", record, offset)
        start, count = unpack_from(">II", record, offset+16)
        assert count * block_size >= length, "Expected contiguous makehybrid fork"
        return volume[start*block_size:start*block_size+length]

    tree = fork(header, 272)
    node_size = u16(tree, 32)
    node_id = u32(tree, 24)
    entries = {}
    while node_id:
        node = tree[node_id*node_size:(node_id+1)*node_size]
        assert node[8] == 255
        for idx in range(u16(node, 10)):
            key = node[u16(node, node_size-2*(idx+1)):]
            value = key[2+u16(key, 0):]
            kind = u16(value, 0)
            if kind in (1, 2):
                name = bytes(key[8:8+2*u16(key, 6)]).decode("utf-16be")
                entries[u32(key, 2), name] = (value, fork(value, 88) if kind == 2 else None)
        node_id = u32(node, 0)
    return entries


def background_alias(volume, created, folder, scene):
    """Finder alias v2. Resolve by catalog ID as well as volume-relative path."""
    filename = "scene.tiff"
    target_date = u32(scene, 12)
    header = pack(">4sHHh28pI2shI64pII8shh16s", b'', 0, 2, 0, volume.encode(),
                  created, b'H+', 0, u32(folder, 8), filename.encode(),
                  u32(scene, 8), target_date, b'', -1, -1, b'')

    def tag(number, data):
        return pack(">hH", number, len(data)) + data + bytes(len(data) % 2)

    def unicode_name(name):
        return pack(">H", len(name)) + name.encode("utf-16be")

    fields = [
        (0, b".background"), (1, pack(">I", u32(folder, 8))),
        (2, f"{volume}:.background:{filename}".encode()),
        (14, unicode_name(filename)), (15, unicode_name(volume)),
        (16, pack(">Q", created << 16)), (17, pack(">Q", target_date << 16)),
        (18, f"/.background/{filename}".encode()), (19, f"/Volumes/{volume}".encode()),
        (-1, b'')
    ]
    alias = header + b''.join(tag(i, data) for i, data in fields)
    return alias[:4] + pack(">H", len(alias)) + alias[6:]


def finder_store(alias):
    # A DS_Store buddy allocator with a DSDB superblock and one B-tree leaf.
    def blob(data):
        return b'blob' + pack(">I", len(data)) + data

    def options(**settings):
        return blob(plistlib.dumps(settings, fmt=plistlib.FMT_BINARY))

    def location(x, y):
        return blob(pack(">IIII", x, y, 0xffffffff, 0xffff0000))

    records = [
        (".", b'bwsp', options(WindowBounds="{{250, 160}, {620, 420}}",
                              ContainerShowSidebar=False, ShowPathbar=False,
                              ShowSidebar=False, ShowStatusBar=False, ShowTabView=False,
                              ShowToolbar=False)),
        (".", b'icvp', options(viewOptionsVersion=1, arrangeBy="none", iconSize=104.0,
                              labelOnBottom=True, textSize=13.0, showIconPreview=True,
                              showItemInfo=False, gridOffsetX=0.0, gridOffsetY=0.0,
                              gridSpacing=100.0, scrollPositionX=0.0, scrollPositionY=0.0,
                              backgroundType=2, backgroundImageAlias=alias,
                              backgroundColorRed=0.14, backgroundColorGreen=0.13,
                              backgroundColorBlue=0.23)),
        (".", b'vSrn', b'long' + pack(">I", 1)),
        (".", b'vstl', b'typeicnv'),
        ("Applications", b'Iloc', location(462, 180)),
        ("PomoVim.app", b'Iloc', location(158, 180))
    ]
    leaf = pack(">II", 0, len(records))
    for name, code, value in records:
        leaf += pack(">I", len(name)) + name.encode("utf-16be") + code + value
    assert len(leaf) <= 4096
    header = pack(">I4sIII16x", 1, b"Bud1", 2048, 2048, 2048)
    tree = pack(">IIIII", 2, 0, len(records), 1, 4096)
    allocator = pack(">IIIII", 3, 0, 2048 | 11, 32 | 5, 4096 | 12).ljust(1032, b'\0')
    allocator += pack(">IB4sI", 1, 4, b"DSDB", 1)
    for order in range(32):
        free = 6 <= order <= 10 or 13 <= order <= 30
        allocator += pack(">II", 1, 1 << order) if free else bytes(4)
    return ((header + tree).ljust(2052, b'\0') + allocator.ljust(2048, b'\0')
            + leaf.ljust(4096, b'\0'))


def install_layout(image_path, staging):
    # makehybrid assigns fresh IDs and timestamps. Populate the reserved store
    # before compressing and checksumming the disk image.
    raw = bytearray(image_path.read_bytes())
    entries = catalog(raw)
    volume, = [name for parent, name in entries if parent == 1]
    root = entries[1, volume][0]
    folder = entries[2, '.background'][0]
    scene, data = entries[u32(folder, 8), 'scene.tiff']
    assert data == (staging / '.background/scene.tiff').read_bytes()
    assert u16(root, 56) & 0x400 and entries[2, '.VolumeIcon.icns'][1]
    link, target = entries[2, 'Applications']
    assert stat.S_ISLNK(u16(link, 42)) and target == b'/Applications'
    # makehybrid sets an unset icon location (-1,-1) on every entry. Clear
    # it inside the app so copying it preserves strict code signature validity.
    def check_bundle(parent, path):
        record, data = entries[parent, path.name]
        if record[58:62] == b'\xff' * 4:
            record[58:62] = bytes(4)
        assert record[48:80] == bytes(32), f"Unexpected Finder metadata on {path.name}"
        if path.is_dir():
            for child in path.iterdir():
                check_bundle(u32(record, 8), child)
        else:
            assert data == path.read_bytes(), f"Image mismatch on {path.name}"
            assert (u16(record, 42) & 0o111) == (path.stat().st_mode & 0o111)

    check_bundle(2, staging / 'PomoVim.app')
    alias = background_alias(volume, u32(root, 12), folder, scene)
    store = entries[2, '.DS_Store'][1]
    store[:] = finder_store(alias)
    image_path.write_bytes(raw)


if __name__ == "__main__":
    install_layout(Path(sys.argv[1]), Path(sys.argv[2]))
