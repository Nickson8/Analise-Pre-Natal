# Staging local entre o E-SUS e o ETL

O E-SUS tem mais de 1000 tabelas (cerca de 250 GB) numa VM a que só um integrante tem acesso. Uma única extração, em SQL versionado e com acesso somente leitura, copia para um Postgres local de Staging (em Docker) apenas o recorte relevante (Gestações e seus atendimentos, cadastros e unidades). O ETL em PySpark lê só do Staging, e os outros integrantes trabalham sobre cópias do Staging, sem acessar a VM. Assim o desenvolvimento fica reprodutível, independente da VM, e não sobrecarrega o banco de origem.
