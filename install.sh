#!/bin/bash

# Função para gerar string aleatória
random() {
    tr </dev/urandom -dc A-Za-z0-9 | head -c5
    echo
}

# Array para gerar blocos IPv6
array=(1 2 3 4 5 6 7 8 9 0 a b c d e f)

gen64() {
    ip64() {
        echo "${array[$RANDOM % 16]}${array[$RANDOM % 16]}${array[$RANDOM % 16]}${array[$RANDOM % 16]}"
    }
    echo "$1:$(ip64):$(ip64):$(ip64):$(ip64)"
}

WORKDIR="/home/proxy-installer"
WORKDATA="${WORKDIR}/data.txt"
mkdir -p $WORKDIR && cd $WORKDIR

IP4=$(curl -4 -s icanhazip.com)
IP6=$(curl -6 -s icanhazip.com | cut -f1-4 -d':')

echo "Internal IPv4 = ${IP4}"
echo "IPv6 subnet prefix = ${IP6}"

echo "Quantos proxies você quer criar? Exemplo: 500"
read COUNT

FIRST_PORT=10000
LAST_PORT=$(($FIRST_PORT + $COUNT))

# Gerar dados de usuários e portas
gen_data() {
    seq $FIRST_PORT $LAST_PORT | while read port; do
        echo "usr$(random)/pass$(random)/$IP4/$port/$(gen64 $IP6)"
    done
}

gen_data >$WORKDATA

# Gerar configuração do 3proxy
gen_3proxy() {
    cat <<EOF
daemon
maxconn 1000
nscache 65536
timeouts 1 5 30 60 180 1800 15 60
setgid 65535
setuid 65535
flush
auth strong

users $(awk -F "/" 'BEGIN{ORS="";} {print $1 ":CL:" $2 " "}' ${WORKDATA})

$(awk -F "/" '{print "auth strong\n" \
"allow " $1 "\n" \
"proxy -6 -n -a -p" $4 " -i" $3 " -e"$5"\n" \
"flush\n"}' ${WORKDATA})
EOF
}

gen_3proxy >/etc/3proxy/3proxy.cfg

# Gerar regras de firewall
gen_iptables() {
    awk -F "/" '{print "iptables -I INPUT -p tcp --dport " $4 " -j ACCEPT"}' ${WORKDATA}
}

gen_iptables >${WORKDIR}/boot_iptables.sh
chmod +x ${WORKDIR}/boot_iptables.sh
bash ${WORKDIR}/boot_iptables.sh

# Adicionar IPv6 às interfaces
gen_ifconfig() {
    awk -F "/" '{print "ifconfig eth0 inet6 add " $5 "/64"}' ${WORKDATA}
}

gen_ifconfig >${WORKDIR}/boot_ifconfig.sh
chmod +x ${WORKDIR}/boot_ifconfig.sh
bash ${WORKDIR}/boot_ifconfig.sh

# Reiniciar proxy
systemctl restart 3proxy

# Gerar arquivo para usuário
awk -F "/" '{print $3 ":" $4 ":" $1 ":" $2 }' ${WORKDATA} > ${WORKDIR}/proxy.txt

echo "✅ Proxies gerados com sucesso!"
echo "Arquivo de saída: ${WORKDIR}/proxy.txt"
