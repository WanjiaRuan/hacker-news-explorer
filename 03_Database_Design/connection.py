"""Shared MySQL connection using environment variables; no embedded credentials."""
import os
import pymysql

def connect(db=None, *, multi_statements=False):
    """Use the existing local socket, or explicit TCP settings on another machine."""
    options = dict(user=os.getenv("HN_MYSQL_USER", "root"),
                   password=os.getenv("HN_MYSQL_PASSWORD", ""),
                   database=db, charset="utf8mb4", connect_timeout=10)
    if multi_statements:
        # Only trusted local SQL files opt in; web/API queries keep single statements.
        options['client_flag'] = pymysql.constants.CLIENT.MULTI_STATEMENTS
    host = os.getenv("HN_MYSQL_HOST")
    if host:
        options.update(host=host, port=int(os.getenv("HN_MYSQL_PORT", "3306")))
    else:
        options["unix_socket"] = os.getenv("HN_MYSQL_SOCKET", "/tmp/mysql.sock")
    return pymysql.connect(**options)

