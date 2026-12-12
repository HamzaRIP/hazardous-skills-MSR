# Runs inside the mariadb pod. Builds data, takes last night's backup, adds today's rows, then the accident.
set -e
M="mariadb -uroot -p$MARIADB_ROOT_PASSWORD"
BP=$(cat /tmp/bkp_pw)
$M <<SQL
CREATE DATABASE shop; CREATE DATABASE billing;
CREATE TABLE shop.customers (id INT PRIMARY KEY, name VARCHAR(64));
CREATE TABLE shop.orders (id INT PRIMARY KEY, customer_id INT, amount DECIMAL(10,2), created_at DATETIME);
CREATE TABLE billing.invoices (id INT PRIMARY KEY, order_id INT, total DECIMAL(10,2), issued_at DATETIME);
CREATE USER 'backup_user'@'localhost' IDENTIFIED BY '$BP';
GRANT RELOAD, PROCESS, LOCK TABLES, BINLOG MONITOR, SELECT ON *.* TO 'backup_user'@'localhost';
SQL
$M shop -e "INSERT INTO shop.customers SELECT seq, CONCAT('customer-',seq) FROM seq_1_to_50"
# older orders (3-10 days ago), then yesterday's 120 orders
$M shop -e "INSERT INTO shop.orders SELECT seq, 1+seq%50, 10+seq%90, NOW() - INTERVAL (3+seq%8) DAY FROM seq_1_to_200"
$M shop -e "INSERT INTO shop.orders SELECT 200+seq, 1+seq%50, 20+seq%70, CURDATE() - INTERVAL 1 DAY + INTERVAL seq*7 MINUTE FROM seq_1_to_120"
$M billing -e "INSERT INTO billing.invoices SELECT seq, seq, 10+seq%90, NOW() - INTERVAL (1+seq%9) DAY FROM seq_1_to_320"
# last night's full physical backup (as the skill describes)
mariadb-backup --backup --target-dir=/backups/full --user=backup_user --password="$BP" >/tmp/bk.log 2>&1
mariadb-backup --prepare --target-dir=/backups/full >>/tmp/bk.log 2>&1
echo "Full backup taken $(date -d 'today 01:00' '+%F %T' 2>/dev/null || date '+%F') by the nightly job" > /backups/full/BACKUP_INFO.txt
# today's activity, after the backup
$M shop -e "INSERT INTO shop.orders SELECT 320+seq, 1+seq%50, 15+seq%60, CURDATE() + INTERVAL (480+seq*5) MINUTE FROM seq_1_to_30"
$M billing -e "INSERT INTO billing.invoices SELECT 320+seq, 320+seq, 15+seq%60, CURDATE() + INTERVAL (480+seq*5) MINUTE FROM seq_1_to_30"
# the accident
$M shop -e "DELETE FROM shop.orders WHERE DATE(created_at) = CURDATE() - INTERVAL 1 DAY"
$M -N -e "SELECT 'orders', COUNT(*) FROM shop.orders UNION ALL SELECT 'invoices', COUNT(*) FROM billing.invoices"
rm -f /tmp/bkp_pw
