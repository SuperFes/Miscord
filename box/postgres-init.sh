#!/bin/sh
# Runs once, when the database volume is first made: a database each for
# Synapse and MAS, with their own users. Synapse wants the C collation.
set -eu
psql -v ON_ERROR_STOP=1 --username postgres <<SQL
CREATE USER synapse WITH PASSWORD '$SYNAPSE_DB_PASSWORD';
CREATE DATABASE synapse OWNER synapse ENCODING 'UTF8' LC_COLLATE 'C' LC_CTYPE 'C' TEMPLATE template0;
CREATE USER mas WITH PASSWORD '$MAS_DB_PASSWORD';
CREATE DATABASE mas OWNER mas;
SQL
