"""Shared paths for the numbered pipeline folders; also supports direct script execution."""
from pathlib import Path
import os
import re
import sys

BASE = Path(__file__).resolve().parents[1]
for folder in ('01_Prerequisites', '02_Data_Collection', '03_Database_Design',
               '04_Queries', '05_Index_Performance_Analysis', '06_Web_Frontend'):
    path = str(BASE / folder)
    if path not in sys.path:
        sys.path.insert(0, path)
DATA = Path(os.environ['HN_DATA_DIR']).expanduser().resolve() if os.getenv('HN_DATA_DIR') else BASE / '02_Data_Collection/data'
CONFIG = BASE / '02_Data_Collection/configuration'
DESIGN = BASE / '03_Database_Design'
SQLS = BASE / '04_Queries/SQLs'
WEB = BASE / '06_Web_Frontend/static'
EXAMPLES = BASE / '07_Examples'


def read_sql(filename):
    """Read the shared query body, omitting Workbench-only example parameters."""
    text = (SQLS / filename).read_text(encoding='utf-8')
    body = text.split('-- BEGIN QUERY\n', 1)[1].split('-- END QUERY', 1)[0].strip().rstrip(';')
    return re.sub(r'@([a-zA-Z_]\w*)', r'%(\1)s', body)
