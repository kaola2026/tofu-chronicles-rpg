# v4 聚落与湿地小批

Ground/how：唯一世界在Growth.fresh生成；旧档Store→Growth.migrate→Session.upgrade对schema4直接原样返回。画面复用原Board，战斗环境由原Rules推进。只改fresh地形，load不套图。

Sketch：A对所有快照铺新版地形会丢损伤/世界，拒绝。B新建显式换初始tiles并记scenery版标；旧档不加标、不改tiles，选择B。地形使用20×16已有类型；地标装饰读取当前type，烧毁/蒸发后不留假材质。无新区域状态机，无模型扇出。

数据形状：Scenery.ROWS为固定初始地形；LANDMARKS为只读坐标/名称；s.scenery可选字符串只决定展示。真实规则仍看s.tiles，不看地区名。原有七敌坐标、营地和成长不改。

可验单元：1新布局/旧精确档保真+地形互动/视线与两路可达，提交。2实际UI地标/平移与完整原规则同Board回归、解包导入，提交后内部包。预算83.9%开工，86–87%收敛，90%硬停，给独立试玩留量。只本机单流。

Model the Domain改变选择：场景是初始数据与只读呈现，不另建区域副本/迁移层。Prove It Works改变选择：用cd75643生成的真实schema4测试夹具比对完整快照，再测实际解包。

已验：source-suite.log原18项含OpenGL与鼠标/仿真触摸全部通过，加scenery为19项。场景测试输出真实安全绕行路径；水改泥增移动消耗、拆墙原位入战、v3完整快照两次存取不变。生成包后再跑同套回归。
