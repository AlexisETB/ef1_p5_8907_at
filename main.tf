provider "aws" {
  region = "us-east-1"
}

locals {
  instance_count = 3               
}

resource "aws_security_group" "instances_sg_alb" {
  name = "instances_alb_sg"
  description = "Security gropu para instancias ec2"
  vpc_id = "vpc-0b3d9f1ade08f39b4"
}

resource "aws_security_group" "alb_sg" {
    name = "alb_sg"
    description = "Security group para ALB"
    vpc_id = "vpc-0b3d9f1ade08f39b4"
}

#Reglas para SG INSTANCIAS
#Entrada
resource "aws_vpc_security_group_ingress_rule" "ssh" {
    security_group_id = aws_security_group.instances_sg_alb.id
    ip_protocol = "tcp"
    to_port = "22"
    from_port = "22"
    cidr_ipv4 = "0.0.0.0/0"
}
resource "aws_vpc_security_group_ingress_rule" "ingreso_80" {
    security_group_id = aws_security_group.instances_sg_alb.id
    ip_protocol = "tcp"
    to_port = "80"
    from_port = "80"
    referenced_security_group_id = aws_security_group.alb_sg.id
}


#Salida
resource "aws_vpc_security_group_egress_rule" "salida_interne" {
    security_group_id = aws_security_group.instances_sg_alb.id
    ip_protocol = "-1"
    cidr_ipv4 = "0.0.0.0/0"
}

#Reglas para SG ALB 
#Entrada
resource "aws_vpc_security_group_ingress_rule" "ingreso_a_alb" {
    security_group_id = aws_security_group.alb_sg.id
    ip_protocol = "tcp"
    to_port = "80"
    from_port = "80"
    cidr_ipv4 = "0.0.0.0/0"
}

#Salida
resource "aws_vpc_security_group_egress_rule" "salida_a_instancias" {
    security_group_id = aws_security_group.alb_sg.id
    ip_protocol = "tcp"
    to_port = "80"
    from_port = "80"
    referenced_security_group_id = aws_security_group.instances_sg_alb.id
}

#Instancias Ec2

resource "aws_instance" "instancias_web" {
    count = local.instance_count
    ami = "ami-00be561c77abfcb70"
    instance_type = "t2.medium"
    key_name = "mi-primera-llaves-at"
    security_groups = [aws_security_group.instances_sg_alb.name]

    vpc_security_group_ids = [ aws_security_group.instances_sg_alb.id]

    tags = {
      Name: "ALB_EC2-${count.index +1}"
    }

    user_data = <<-USER_DATA
    #!/bin/bash
    sudo dnf update -y
    sudo dnf install -y httpd
    sudo dnf install -y git 
    sudo systemctl enable --now httpd
    git clone https://github.com/edison-89/app-web-cloud.git

    cp -r app-web-cloud/. /var/www/html/

    sed -i "s/HOSTNAME/$(hostname)/g" /var/www/html/index.html

    echo "<h1>OK</h1>" > /var/www/html/health.html

    USER_DATA
}

#Creacion ALB
resource "aws_lb" "alb_web" {
    name = "alb-web-terraform"
    internal = false
    load_balancer_type = "application"
    ip_address_type = "ipv4"
    security_groups = [ aws_security_group.alb_sg.id ]
    subnets = ["subnet-0dea39b67a2784986", "subnet-010f7190437900f92", "subnet-0c81991f7549f0d75", "subnet-0ca42bbe1c44d2dc7", "subnet-0be6cb76cbefa2b14", "subnet-06fc620a400040724" ]
}

#tg group
resource "aws_lb_target_group" "target_group_alb" {
  name = "alb-tg-terraform"
  port = 80
  protocol = "HTTP"
  protocol_version = "HTTP1"
  target_type = "instance"
  vpc_id = "vpc-0b3d9f1ade08f39b4"
  load_balancing_algorithm_type = "round_robin"

  #HeaLTH
  health_check {
    enabled = true
    protocol = "HTTP"
    port = 80
    path = "/health.html"
    matcher = "200"
    interval = 30
    timeout = 5
    healthy_threshold = 3
    unhealthy_threshold = 3
  }

  tags = {
    Name = "alb_tg_terraform"
  }
}

#Registro
resource "aws_lb_target_group_attachment" "target_group_attach_alb" {
  count = local.instance_count
  target_group_arn = aws_lb_target_group.target_group_alb.arn
  target_id = aws_instance.instancias_web[count.index].id
  port = 80

}

#listener
resource "aws_lb_listener" "listener_alb" {
    port = 80
    protocol = "HTTP"
    load_balancer_arn = aws_lb.alb_web.arn
    default_action {
      type = "forward"
      target_group_arn = aws_lb_target_group.target_group_alb.arn
    }
}