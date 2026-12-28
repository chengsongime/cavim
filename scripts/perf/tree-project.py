"""Create a reproducible hierarchy with 100 instances per bank including the bank."""
import argparse
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument('directory', type=Path)
parser.add_argument('instances', type=int, choices=(10000, 50000))
args = parser.parse_args()
root = args.directory
root.mkdir()
(root / 'lazyverilog.toml').write_text('[design]\nvcode = "design.f"\n[lint]\nenable = false\n')
(root / 'design.f').write_text('leaf.sv\nbank.sv\ntop.sv\n')
(root / 'leaf.sv').write_text('module leaf;\nendmodule\n')
for name, child, count in [('bank', 'leaf', 99), ('top', 'bank', args.instances // 100)]:
    rows = [f'    {child} u_{child}_{i:03} ();' for i in range(count)]
    (root / f'{name}.sv').write_text('\n'.join([f'module {name};', *rows, 'endmodule', '']))
